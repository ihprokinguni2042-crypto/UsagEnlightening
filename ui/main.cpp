#include "usagecontroller.hpp"

#include <QAction>
#include <QApplication>
#include <QCommandLineOption>
#include <QCommandLineParser>
#include <QCursor>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QMenu>
#include <QPainter>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QScreen>
#include <QStandardPaths>
#include <QSystemTrayIcon>

namespace {

QString executablePath(const QString &candidate)
{
    const QFileInfo file(candidate);
    return file.isFile() && file.isExecutable() ? file.absoluteFilePath() : QString{};
}

QString findBackend(const QString &overridePath)
{
    if (!overridePath.isEmpty())
        return executablePath(overridePath);

    const QString name = QStringLiteral("usagenlightening");
    const QDir executableDir(QCoreApplication::applicationDirPath());
    const QString sidecar = executablePath(executableDir.filePath(name));
    if (!sidecar.isEmpty())
        return sidecar;

    const QStringList roots{executableDir.absolutePath(), executableDir.absoluteFilePath("..")};
    for (const auto &root : roots) {
        for (const auto &profile : {QStringLiteral("debug"), QStringLiteral("release")}) {
            const auto candidate = QDir(root).filePath(QStringLiteral("target/%1/%2").arg(profile, name));
            const auto executable = executablePath(candidate);
            if (!executable.isEmpty())
                return executable;
        }
    }
    return QStandardPaths::findExecutable(name);
}

QIcon usageIcon(const QColor &accent)
{
    QPixmap pixmap(64, 64);
    pixmap.fill(Qt::transparent);
    QPainter painter(&pixmap);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.setPen(Qt::NoPen);
    painter.setBrush(QColor(QStringLiteral("#2e173d")));
    painter.drawRoundedRect(QRectF(2, 2, 60, 60), 17, 17);
    painter.setBrush(accent);
    constexpr std::array<int, 4> heights{13, 23, 18, 33};
    for (size_t index = 0; index < heights.size(); ++index) {
        if (index > 1)
            painter.setBrush(QColor(QStringLiteral("#ff738f")));
        painter.drawRoundedRect(QRectF(15 + 9 * index, 47 - heights[index], 6, heights[index]), 3, 3);
    }
    return QIcon(pixmap);
}

QQuickWindow *findWindow(const QString &name)
{
    for (auto *window : QGuiApplication::allWindows()) {
        if (window->objectName() == name)
            return qobject_cast<QQuickWindow *>(window);
    }
    return nullptr;
}

int runSmokeTest(QApplication &app, QQmlApplicationEngine &engine, UsageController &controller,
                 bool &qmlWarning, const QString &capturePath)
{
    auto *dashboard = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
    if (!dashboard) {
        qWarning("The QML smoke test could not create the dashboard window.");
        return 1;
    }

    QTimer::singleShot(80, dashboard, [dashboard] {
        QMetaObject::invokeMethod(dashboard, "showHistoryPage");
    });
    QTimer::singleShot(105, &controller, [&controller] {
        controller.filterHistory(QStringLiteral("OpenCode"));
    });
    QTimer::singleShot(135, &controller, [&controller] {
        controller.filterHistory({});
    });
    QTimer::singleShot(160, dashboard, [dashboard] {
        QMetaObject::invokeMethod(dashboard, "showPreferencesPage");
    });
    QTimer::singleShot(240, dashboard, [dashboard] {
        QMetaObject::invokeMethod(dashboard, "showOverviewPage");
    });
    QTimer::singleShot(300, dashboard, [dashboard] {
        QMetaObject::invokeMethod(dashboard, "openCapsuleIsland");
    });
    QTimer::singleShot(510, &app, [&app, dashboard, &qmlWarning, capturePath] {
        const std::array captures{
            std::pair{dashboard, QStringLiteral("usagenlightening-dashboard.png")},
            std::pair{findWindow(QStringLiteral("capsuleWindow")),
                      QStringLiteral("usagenlightening-capsule.png")},
            std::pair{findWindow(QStringLiteral("usageIslandWindow")),
                      QStringLiteral("usagenlightening-island.png")}
        };
        const QDir directory(capturePath);
        bool success = !qmlWarning && (capturePath.isEmpty() || directory.mkpath("."));
        for (const auto &[window, filename] : captures) {
            const auto frame = window && window->isVisible() ? window->grabWindow() : QImage{};
            if (frame.isNull() || (!capturePath.isEmpty() && !frame.save(directory.filePath(filename)))) {
                qWarning().noquote() << "The QML smoke test could not capture" << filename;
                success = false;
            }
        }
        app.exit(success ? 0 : 1);
    });
    return app.exec();
}

} // namespace

int main(int argc, char *argv[])
{
    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("UsagEnlightening"));
    app.setApplicationVersion(QStringLiteral("0.1.0"));
    app.setQuitOnLastWindowClosed(false);

    QCommandLineParser parser;
    parser.setApplicationDescription(QStringLiteral("Local AI usage for the Linux desktop."));
    parser.addHelpOption();
    parser.addVersionOption();
    const QCommandLineOption smokeOption(QStringLiteral("smoke-test"),
                                         QStringLiteral("Render QML with an isolated fixture and exit."));
    const QCommandLineOption captureOption(QStringLiteral("capture-dir"),
                                            QStringLiteral("Save rendered smoke-test PNGs in the given directory."),
                                            QStringLiteral("directory"));
    const QCommandLineOption trayOption(QStringLiteral("tray"),
                                        QStringLiteral("Start without opening the dashboard when a tray is available."));
    const QCommandLineOption backendOption(QStringLiteral("backend"),
                                           QStringLiteral("Use the executable at the given path."),
                                           QStringLiteral("path"));
    parser.addOption(smokeOption);
    parser.addOption(captureOption);
    parser.addOption(trayOption);
    parser.addOption(backendOption);
    parser.process(app);
    const bool smoke = parser.isSet(smokeOption);
    if (!smoke && parser.isSet(captureOption)) {
        qCritical("--capture-dir requires --smoke-test.");
        return 2;
    }

    QQuickStyle::setStyle(QStringLiteral("Basic"));
    QQuickWindow::setDefaultAlphaBuffer(true);
    UsageController controller(smoke ? QString{} : findBackend(parser.value(backendOption)), !smoke);
    const bool trayAvailable = !smoke && QSystemTrayIcon::isSystemTrayAvailable();
    controller.setTrayAvailable(trayAvailable);
    controller.setStartDashboard(!trayAvailable || !parser.isSet(trayOption));
    app.setWindowIcon(usageIcon(controller.accent()));

    if (smoke) {
        controller.setReducedMotion(true);
        QFile fixture(QStringLiteral(":/ui/tests/smoke.json"));
        if (!fixture.open(QIODevice::ReadOnly)) {
            qWarning("The QML smoke fixture could not be opened.");
            return 1;
        }
        const auto report = usage::parseReport(fixture.readAll());
        if (!report || report->isEmpty()) {
            qWarning("The QML smoke fixture did not contain a valid report.");
            return 1;
        }
        controller.acceptReport(QStringLiteral("day"), *report);
    }

    QMenu trayMenu;
    QSystemTrayIcon tray(usageIcon(controller.accent()));
    QTimer trayMonitor;
    if (!smoke) {
        auto *quickUsage = trayMenu.addAction(QStringLiteral("Quick usage"));
        auto *open = trayMenu.addAction(QStringLiteral("Open dashboard"));
        auto *refresh = trayMenu.addAction(QStringLiteral("Refresh now"));
        auto *capsule = trayMenu.addAction(QStringLiteral("Show capsule"));
        trayMenu.addSeparator();
        auto *quit = trayMenu.addAction(QStringLiteral("Quit"));

        capsule->setCheckable(true);
        capsule->setChecked(controller.capsuleVisible());
        tray.setContextMenu(&trayMenu);
        tray.setToolTip(QStringLiteral("UsagEnlightening"));
        const auto openIsland = [&controller, &tray] {
            const QRect bounds = tray.geometry();
            controller.requestIsland(bounds.isValid() ? bounds : QRect(QCursor::pos(), QSize(1, 1)));
        };
        QObject::connect(quickUsage, &QAction::triggered, &controller, openIsland);
        QObject::connect(open, &QAction::triggered, &controller, &UsageController::showDashboard);
        QObject::connect(refresh, &QAction::triggered, &controller, &UsageController::refresh);
        QObject::connect(capsule, &QAction::triggered, &controller, &UsageController::setCapsuleVisible);
        QObject::connect(quit, &QAction::triggered, &controller, &UsageController::quit);
        QObject::connect(&controller, &UsageController::busyChanged, refresh, [&] {
            refresh->setEnabled(!controller.busy());
        });
        QObject::connect(&controller, &UsageController::preferencesChanged, &tray, [&] {
            capsule->setChecked(controller.capsuleVisible());
            tray.setIcon(usageIcon(controller.accent()));
        });
        QObject::connect(&tray, &QSystemTrayIcon::activated, &controller,
                         [openIsland](QSystemTrayIcon::ActivationReason reason) {
                             if (reason == QSystemTrayIcon::Trigger)
                                 openIsland();
                         });
        QObject::connect(&trayMonitor, &QTimer::timeout, &tray, [&] {
            const bool available = QSystemTrayIcon::isSystemTrayAvailable();
            if (available == controller.trayAvailable())
                return;
            controller.setTrayAvailable(available);
            tray.setVisible(available);
            if (!available)
                controller.showDashboard();
        });
        tray.setVisible(trayAvailable);
        trayMonitor.start(5000);
    }

    bool qmlWarning = false;
    QQmlApplicationEngine engine;
    engine.setInitialProperties({{QStringLiteral("usage"), QVariant::fromValue(&controller)}});
    QObject::connect(&engine, &QQmlApplicationEngine::warnings, &app,
                     [&qmlWarning](const QList<QQmlError> &warnings) {
                         qmlWarning |= !warnings.isEmpty();
                     });
    engine.load(QUrl(QStringLiteral("qrc:/ui/qml/Main.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;

    if (smoke)
        return runSmokeTest(app, engine, controller, qmlWarning, parser.value(captureOption));

    auto *capsule = findWindow(QStringLiteral("capsuleWindow"));
    if (capsule && app.primaryScreen() && QGuiApplication::platformName() == QStringLiteral("xcb")) {
        const auto desktop = app.primaryScreen()->availableGeometry();
        capsule->setPosition(desktop.right() - capsule->width() - 24, desktop.top() + 24);
    }

    QTimer::singleShot(0, &controller, &UsageController::refresh);
    return app.exec();
}
