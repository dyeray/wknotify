#include "Autostart.h"
#include <QApplication>
#include <QFile>
#include <QLocalServer>
#include <QLocalSocket>
#include <QLockFile>
#include <QMenu>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QStandardPaths>
#include <QSystemTrayIcon>
#include <QTimer>
#include <QWindow>
#include <QtWebEngineQuick/qtwebenginequickglobal.h>

#ifdef Q_OS_LINUX
#include <LayerShellQt/Window>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <wayland-client.h>
#include <cstring>

static bool supportsLayerShell()
{
    auto *wayland = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>();
    if (!wayland)
        return false;

    bool supported = false;
    const wl_registry_listener listener{
        [](void *result, wl_registry *, uint32_t, const char *name, uint32_t version) {
            if (version >= 4 && std::strcmp(name, "zwlr_layer_shell_v1") == 0)
                *static_cast<bool *>(result) = true;
        },
        [](void *, wl_registry *, uint32_t) {},
    };
    auto *display = wayland->display();
    auto *registry = wl_display_get_registry(display);
    wl_registry_add_listener(registry, &listener, &supported);
    wl_display_roundtrip(display);
    wl_registry_destroy(registry);
    return supported;
}
#endif

class Desktop : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QObject *autostart READ autostart CONSTANT)
    Q_PROPERTY(bool anchored READ anchored CONSTANT)
    Q_PROPERTY(QString reviewScript READ reviewScript CONSTANT)

public:
    Desktop()
    {
#ifdef Q_OS_LINUX
        floating = supportsLayerShell();
        auto bus = QDBusConnection::sessionBus();
        bus.connect("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                    "org.freedesktop.Notifications", "ActionInvoked",
                    this, SLOT(notificationAction(uint,QString)));
#endif
        auto *review = menu.addAction(tr("Review now"), this, &Desktop::reviewRequested);
        auto *login = menu.addAction(tr("Sign in"), this, &Desktop::signInRequested);
        login->setVisible(false);
        connect(this, &Desktop::signedInChanged, login, [login](bool signedIn) { login->setVisible(!signedIn); });
        auto *pause = menu.addAction(tr("Pause reminders"), this, &Desktop::pauseRequested);
        connect(this, &Desktop::pauseLabelChanged, pause, &QAction::setText);
        menu.addAction(tr("Settings"), this, &Desktop::settingsRequested);
        menu.addSeparator();
        menu.addAction(tr("Quit"), qApp, &QApplication::quit);

        tray.setIcon(QIcon(":/src/wknotify.svg"));
        tray.setToolTip(tr("WaniKani review reminders"));
        tray.setContextMenu(&menu);
        connect(&tray, &QSystemTrayIcon::activated, review, [review](auto reason) {
            if (reason == QSystemTrayIcon::Trigger)
                review->trigger();
        });
        timer.setTimerType(Qt::PreciseTimer);
        connect(&timer, &QTimer::timeout, this, &Desktop::timerExpired);
        tray.show();
    }

    QObject *autostart() { return &startup; }
    bool anchored() const { return floating; }

    QString reviewScript() const
    {
        QFile file(":/src/review.js");
        return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.readAll()) : QString();
    }

    Q_INVOKABLE void repaintCard(QWindow *window) { window->requestUpdate(); }

    Q_INVOKABLE void anchor(QWindow *window) const
    {
#ifdef Q_OS_LINUX
        if (!floating || !window)
            return;
        auto *surface = LayerShellQt::Window::get(window);
        surface->setScope("wknotify");
        surface->setAnchors({LayerShellQt::Window::AnchorBottom, LayerShellQt::Window::AnchorRight});
        surface->setLayer(LayerShellQt::Window::LayerTop);
        surface->setMargins(QMargins(0, 0, 16, 16));
        surface->setExclusiveZone(0);
        surface->setWantsToBeOnActiveScreen(true);
        surface->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityOnDemand);
        surface->setActivateOnShow(false);
#else
        Q_UNUSED(window);
#endif
    }

    Q_INVOKABLE void schedule(int minutes, bool paused)
    {
        timer.stop();
        if (!paused)
            timer.start(qBound(1, minutes, 1440) * 60 * 1000);
        emit pauseLabelChanged(paused ? tr("Resume reminders") : tr("Pause reminders"));
    }

    Q_INVOKABLE void remind(const QString &message, const QString &action, bool soundEnabled)
    {
#ifdef Q_OS_LINUX
        auto *watcher = notifyCall("GetCapabilities");
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, message, action, soundEnabled, watcher] {
            const QDBusPendingReply<QStringList> reply = *watcher;
            watcher->deleteLater();
            if (!reply.isValid() || !reply.value().contains("actions")) {
                revealReminder(action);
                return;
            }

            const QString label = action == "login" ? tr("Sign in") : tr("Open reviews");
            QVariantMap hints;
            if (!soundEnabled)
                hints.insert(QStringLiteral("suppress-sound"), true);
            auto *notification = notifyCall("Notify",
                {tr("wknotify"), notificationId, QString("io.github.wknotify"), tr("WaniKani reviews"),
                 message, QStringList{"default", label}, hints, 10000});
            connect(notification, &QDBusPendingCallWatcher::finished, this, [this, action, notification] {
                const QDBusPendingReply<uint> result = *notification;
                notification->deleteLater();
                if (result.isValid()) {
                    notificationId = result.value();
                    notificationTarget = action;
                } else {
                    revealReminder(action);
                }
            });
        });
#else
        Q_UNUSED(soundEnabled);
        Q_UNUSED(message);
        revealReminder(action);
#endif
    }

signals:
    void reviewRequested();
    void signInRequested();
    void signedInChanged(bool signedIn);
    void pauseRequested();
    void settingsRequested();
    void timerExpired();
    void pauseLabelChanged(const QString &label);

private slots:
    void notificationAction(uint id, const QString &action)
    {
        if (id != notificationId || (action != "default" && action != "open"))
            return;
        notificationId = 0;
        revealReminder(notificationTarget);
    }

private:
#ifdef Q_OS_LINUX
    QDBusPendingCallWatcher *notifyCall(const QString &method, const QVariantList &args = {})
    {
        auto call = QDBusMessage::createMethodCall("org.freedesktop.Notifications",
            "/org/freedesktop/Notifications", "org.freedesktop.Notifications", method);
        call.setArguments(args);
        return new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(call, 3000), this);
    }
#endif

    void revealReminder(const QString &action)
    {
        if (action == "login")
            emit signInRequested();
        else
            emit reviewRequested();
    }

    Autostart startup;
    QMenu menu;
    QSystemTrayIcon tray;
    QTimer timer;
    bool floating = false;
    uint notificationId = 0;
    QString notificationTarget;
};

int main(int argc, char **argv)
{
    QCoreApplication::setOrganizationName("wknotify");
    QCoreApplication::setApplicationName("wknotify");
#ifdef Q_OS_LINUX
    qputenv("QT_QPA_PLATFORM", "wayland");
#endif
    QtWebEngineQuick::initialize();
    QApplication app(argc, argv);
    QQuickStyle::setStyle("Fusion");
    app.setDesktopFileName("io.github.wknotify");
    app.setQuitOnLastWindowClosed(false);

    const QString runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    const QString socketName = runtime.isEmpty() ? QString("wknotify") : runtime + "/wknotify";
    QLockFile lock(socketName + ".lock");
    lock.setStaleLockTime(0);
    const bool direct = app.arguments().contains("--review");
    if (!lock.tryLock()) {
        if (!direct)
            return 0;
        QLocalSocket client;
        client.connectToServer(socketName);
        if (client.waitForConnected(500))
            return 0;
        qWarning("wknotify is already running or its instance lock could not be opened.");
        return 1;
    }

    QLocalServer server;
    server.setSocketOptions(QLocalServer::UserAccessOption);
    QLocalServer::removeServer(socketName);
    if (!server.listen(socketName)) {
        qWarning("Could not start wknotify's local activation socket.");
        return 1;
    }

    Desktop desktop;
    QQmlApplicationEngine engine;
    engine.setInitialProperties({{"desktop", QVariant::fromValue(&desktop)}});
    engine.load(QUrl("qrc:/src/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;

    QObject::connect(&server, &QLocalServer::newConnection, &desktop, [&server, &desktop] {
        while (auto *connection = server.nextPendingConnection())
            connection->deleteLater();
        emit desktop.reviewRequested();
    });
    if (direct)
        QTimer::singleShot(0, &desktop, &Desktop::reviewRequested);
    return app.exec();
}

#include "main.moc"
