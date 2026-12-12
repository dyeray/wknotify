#include "Autostart.h"
#include <QTemporaryDir>

int main(int argc, char **argv)
{
    QTemporaryDir config;
    if (!config.isValid() || !qputenv("XDG_CONFIG_HOME", config.path().toUtf8()))
        return 1;
    QCoreApplication app(argc, argv);
    if (QFile::exists("/.flatpak-info"))
        return 77;

    Autostart startup;
    bool saved = false;
    QObject::connect(&startup, &Autostart::finished, [&](bool ok) { saved = ok; });
    if (startup.enabled())
        return 2;
    startup.apply(true);
    QFile file(config.filePath("autostart/io.github.wknotify.desktop"));
    if (!saved || !startup.enabled() || !file.open(QIODevice::ReadOnly))
        return 3;
    const auto data = file.readAll();
    if (!data.contains("Type=Application\n") || !data.contains("Exec=\"/") || data.contains("--review"))
        return 4;
    file.close();
    saved = false;
    startup.apply(false);
    if (!saved || startup.enabled() || file.exists())
        return 5;

    // A non-directory must fail without claiming the setting was saved.
    if (!QDir(config.path()).rmdir("autostart"))
        return 6;
    QFile blocker(config.filePath("autostart"));
    if (!blocker.open(QIODevice::WriteOnly))
        return 7;
    startup.apply(true);
    return saved || startup.enabled() ? 8 : 0;
}
