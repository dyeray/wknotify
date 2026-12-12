#pragma once

#include <QObject>
#ifdef Q_OS_LINUX
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
#include <QFile>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <QUuid>
#endif

class Autostart : public QObject
{
    Q_OBJECT
public:
    Q_INVOKABLE bool enabled() const
    {
#ifdef Q_OS_LINUX
        // The portal has no getter. Remember only its confirmed response.
        if (sandboxed)
            return QSettings().value("portalAutostart", false).toBool();
        return QFile::exists(entry) &&
               !QSettings(entry, QSettings::IniFormat).value("Desktop Entry/Hidden", false).toBool();
#else
        return false;
#endif
    }

    Q_INVOKABLE void apply(bool enable)
    {
#ifdef Q_OS_LINUX
        if (!sandboxed) {
            emit finished(updateEntry(enable));
            return;
        }
        if (!path.isEmpty())
            return;
        auto bus = QDBusConnection::sessionBus();
        const QString token = "wknotify_" + QUuid::createUuid().toString(QUuid::Id128);
        path = "/org/freedesktop/portal/desktop/request/" +
               bus.baseService().mid(1).replace('.', '_') + "/" + token;
        requested = enable;
        if (!bus.connect(service, path, request, "Response", this, SLOT(response(uint,QVariantMap)))) {
            complete(false);
            return;
        }
        auto call = QDBusMessage::createMethodCall(service, "/org/freedesktop/portal/desktop",
            "org.freedesktop.portal.Background", "RequestBackground");
        call << QString() << QVariantMap{
            {"handle_token", token}, {"autostart", enable},
            {"commandline", QStringList{"wknotify"}},
            {"reason", tr("Show WaniKani review reminders from the system tray.")}};
        auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(call), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, current = path](auto *reply) {
            const QDBusPendingReply<QDBusObjectPath> result = *reply;
            reply->deleteLater();
            if (path == current && (result.isError() || result.value().path() != current))
                complete(false);
        });
        QTimer::singleShot(120000, this, [this, current = path] {
            if (path == current) {
                QDBusConnection::sessionBus().asyncCall(
                    QDBusMessage::createMethodCall(service, path, request, "Close"));
                complete(false);
            }
        });
#else
        Q_UNUSED(enable);
        emit finished(false);
#endif
    }

signals:
    void finished(bool success);

#ifdef Q_OS_LINUX
private slots:
    void response(uint code, const QVariantMap &results)
    {
        if (path.isEmpty())
            return;
        const bool confirmed = code == 0 && results.contains("autostart");
        const bool active = results.value("autostart").toBool();
        if (confirmed)
            QSettings().setValue("portalAutostart", active);
        complete(confirmed && active == requested);
    }

private:
    void complete(bool success)
    {
        QDBusConnection::sessionBus().disconnect(service, path, request, "Response",
                                                this, SLOT(response(uint,QVariantMap)));
        path.clear();
        emit finished(success);
    }

    bool updateEntry(bool enable) const
    {
        if (!enable)
            return !QFile::exists(entry) || QFile::remove(entry);
        if (!QDir().mkpath(directory))
            return false;

        // Quote the executable for both desktop entry escaping and Exec parsing.
        QString command = QCoreApplication::applicationFilePath();
        command.replace("%", "%%");
        for (const QChar ch : QStringLiteral("\\\"`$"))
            command.replace(QString(ch), QStringLiteral("\\") + ch);
        command.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r");
        const auto data = ("[Desktop Entry]\nType=Application\nName=wknotify\nExec=\"" +
                           command + "\"\nIcon=io.github.wknotify\n").toUtf8();
        QSaveFile file(entry);
        return file.open(QIODevice::WriteOnly) && file.write(data) == data.size() && file.commit();
    }

    const bool sandboxed = QFile::exists("/.flatpak-info");
    const QString directory = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
                              + "/autostart";
    const QString entry = directory + "/io.github.wknotify.desktop";
    const QString service = "org.freedesktop.portal.Desktop";
    const QString request = "org.freedesktop.portal.Request";
    QString path;
    bool requested = false;
#endif
};
