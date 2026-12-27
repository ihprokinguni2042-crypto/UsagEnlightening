#include "report.hpp"
#include "usagecontroller.hpp"

#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

namespace {

const QByteArray sample = R"({"rows":[
    {"period":"2026-01-01","harness":"Test A","model":"Known model","input":10,"output":4},
    {"period":"2026-01-03","harness":"Test A","model":"Known model","input":20,"output":0,"tools":0},
    {"period":"2026-01-03","harness":"Test B","model":null,"input":null,"output":7}
]})";

bool writeBackend(const QString &path, const QByteArray &body)
{
    QFile script(path);
    if (!script.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;
    const QByteArray bytes = "#!/bin/sh\n" + body + '\n';
    if (script.write(bytes) != bytes.size())
        return false;
    script.close();
    return script.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner
                                 | QFileDevice::ExeOwner);
}

QByteArray response(const QByteArray &json)
{
    return "cat <<'USAGE_TEST_DATA'\n" + json + "\nUSAGE_TEST_DATA";
}

} // namespace

class DesktopTest final : public QObject
{
    Q_OBJECT

private slots:
    void validatesJsonAndPreservesExactIntegers();
    void summarizesPartialCoverageAndDateGaps();
    void historyFiltersWithoutLosingUnknownCounts();
    void queuesReportAfterRunningRefresh();
    void retainsLoadedUsageOnBackendFailure();
    void backendErrorsAreReportedWithoutOutput();
    void displayPreferencesAreBounded();
    void preferencesAreRestoredFromIsolatedSettings();
    void positionsIslandOnTheTrayScreen();
};

void DesktopTest::validatesJsonAndPreservesExactIntegers()
{
    QVERIFY(usage::parseReport(R"({"rows":[]})").has_value());
    QVERIFY(!usage::parseReport("[]"));
    QVERIFY(!usage::parseReport(R"({"rows":[{}]})"));
    QVERIFY(!usage::parseReport(R"({"rows":[{"period":"2026-02-30","harness":"A","model":"M"}]})"));
    QVERIFY(!usage::parseReport(R"({"rows":[{"period":"2026-01-01","harness":"A","model":"M","input":-1}]})"));
    QVERIFY(!usage::parseReport(R"({"rows":[{"period":"2026-01-01","harness":"A","model":"M","output":1.5}]})"));
    QVERIFY(!usage::parseReport(R"({"rows":[{"period":"2026-01-01","harness":"A","model":"M","tools":"1"}]})"));
    const auto result = usage::parseReport(R"({"rows":[{"period":"2026-01-01","harness":"A","model":"M","input":9007199254740993}]})");
    QVERIFY(result);
    QCOMPARE(result->front().counts[usage::Input].value(), quint64{9007199254740993});
    QCOMPARE(usage::countText(result->front().counts[usage::Input]),
             QStringLiteral("9,007,199,254,740,993"));
}

void DesktopTest::summarizesPartialCoverageAndDateGaps()
{
    const auto parsed = usage::parseReport(sample);
    QVERIFY(parsed);
    const auto report = usage::summarize(*parsed, QStringLiteral("day"));
    QCOMPARE(report.value(QStringLiteral("date")).toString(), QStringLiteral("Jan 3, 2026"));
    QCOMPARE(report.value(QStringLiteral("total")).toString(), QStringLiteral("≥27"));
    QCOMPARE(report.value(QStringLiteral("cached")).toMap().value(QStringLiteral("text")).toString(),
             QStringLiteral("—"));
    QCOMPARE(report.value(QStringLiteral("tools")).toMap().value(QStringLiteral("text")).toString(),
             QStringLiteral("≥0"));
    QCOMPARE(report.value(QStringLiteral("output")).toMap().value(QStringLiteral("text")).toString(),
             QStringLiteral("7"));
    const auto entries = report.value(QStringLiteral("timeline")).toList();
    QCOMPARE(entries.size(), 14);
    QVERIFY(entries.last().toMap().value(QStringLiteral("partial")).toBool());
    const auto gap = entries.at(entries.size() - 2).toMap();
    QCOMPARE(gap.value(QStringLiteral("date")).toString(), QStringLiteral("2026-01-02"));
    QVERIFY(!gap.value(QStringLiteral("present")).toBool());
    const auto pairs = report.value(QStringLiteral("pairs")).toList();
    QCOMPARE(pairs.size(), 2);
    QCOMPARE(pairs.first().toMap().value(QStringLiteral("harness")).toString(), QStringLiteral("Test A"));
    QCOMPARE(pairs.first().toMap().value(QStringLiteral("inputRatio")).toDouble(), 1.0);
    QCOMPARE(pairs.last().toMap().value(QStringLiteral("model")).toString(), QStringLiteral("Unknown model"));
    QCOMPARE(pairs.last().toMap().value(QStringLiteral("outputRatio")).toDouble(), 0.35);
    const auto models = report.value(QStringLiteral("models")).toList();
    QCOMPARE(models.size(), 2);
    QCOMPARE(models.last().toMap().value(QStringLiteral("label")).toString(),
             QStringLiteral("Unknown model"));
}

void DesktopTest::historyFiltersWithoutLosingUnknownCounts()
{
    const auto rows = usage::parseReport(sample);
    QVERIFY(rows);
    HistoryModel history;
    history.setRows(*rows);
    QCOMPARE(history.rowCount(), 3);
    history.setFilter(QStringLiteral("  test b "));
    QCOMPARE(history.rowCount(), 1);
    const auto roles = history.roleNames();
    const auto row = history.index(0);
    QCOMPARE(history.data(row, roles.key("modelText")).toString(), QStringLiteral("Unknown model"));
    QCOMPARE(history.data(row, roles.key("inputText")).toString(), QStringLiteral("—"));
    QCOMPARE(history.data(row, roles.key("outputText")).toString(), QStringLiteral("7"));
    history.setFilter(QStringLiteral("2026-01-01"));
    QCOMPARE(history.rowCount(), 1);
    QCOMPARE(history.data(history.index(0), roles.key("inputText")).toString(), QStringLiteral("10"));
    history.setFilter(QString{});
    QCOMPARE(history.rowCount(), 3);
}

void DesktopTest::queuesReportAfterRunningRefresh()
{
    QTemporaryDir temporary;
    QVERIFY(temporary.isValid());
    const auto backend = temporary.filePath(QStringLiteral("fake backend executable"));
    const auto monthly = R"({"rows":[{"period":"2026-01-01","harness":"Month","model":"Report","input":2,"output":1}]})";
    QVERIFY(writeBackend(backend,
        "case \"$*\" in\n"
        "refresh)\n" + response(sample) + "\n;;\n"
        "report\\ month)\n" + response(monthly) + "\n;;\n"
        "*) exit 13 ;;\nesac"));
    UsageController controller(backend, false);
    QSignalSpy daily(&controller, &UsageController::dailyChanged);

    controller.refresh();
    controller.setGroup(QStringLiteral("week"));
    controller.setGroup(QStringLiteral("month"));
    QTRY_VERIFY_WITH_TIMEOUT(controller.ready() && !controller.busy(), 4000);
    QCOMPARE(daily.count(), 1);
    QCOMPARE(controller.group(), QStringLiteral("month"));
    QCOMPARE(controller.overview().value(QStringLiteral("total")).toString(), QStringLiteral("3"));
    QCOMPARE(controller.daily().value(QStringLiteral("total")).toString(), QStringLiteral("≥27"));
    QCOMPARE(controller.history()->rowCount(), 1);
    QVERIFY(controller.error().isEmpty());
    QVERIFY(!controller.lastRefresh().isEmpty());
}

void DesktopTest::retainsLoadedUsageOnBackendFailure()
{
    QTemporaryDir temporary;
    QVERIFY(temporary.isValid());
    const auto backend = temporary.filePath(QStringLiteral("test-backend"));
    QVERIFY(writeBackend(backend, response(sample)));
    UsageController controller(backend, false);
    controller.refresh();
    QTRY_VERIFY_WITH_TIMEOUT(controller.ready() && !controller.busy(), 4000);
    QVERIFY(writeBackend(backend, "printf '%s' 'fixture diagnostic' >&2\nexit 7"));
    controller.refresh();
    QTRY_VERIFY_WITH_TIMEOUT(!controller.busy(), 4000);
    QVERIFY(controller.error().contains(QStringLiteral("code 7")));
    QVERIFY(!controller.error().contains(QStringLiteral("fixture diagnostic")));
    QCOMPARE(controller.history()->rowCount(), 3);
    QCOMPARE(controller.overview().value(QStringLiteral("total")).toString(), QStringLiteral("≥27"));
}

void DesktopTest::backendErrorsAreReportedWithoutOutput()
{
    QTemporaryDir temporary;
    QVERIFY(temporary.isValid());
    UsageController missing(temporary.filePath(QStringLiteral("missing")), false);
    missing.refresh();
    QTRY_VERIFY_WITH_TIMEOUT(!missing.busy(), 4000);
    QVERIFY(missing.error().contains(QStringLiteral("could not be started")));
    QVERIFY(!missing.ready());

    const auto backend = temporary.filePath(QStringLiteral("test-backend"));
    QVERIFY(writeBackend(backend, "printf '%s' 'malformed-report'"));
    UsageController invalid(backend, false);
    invalid.refresh();
    QTRY_VERIFY_WITH_TIMEOUT(!invalid.busy(), 4000);
    QVERIFY(invalid.error().contains(QStringLiteral("invalid usage report")));
    QVERIFY(!invalid.error().contains(QStringLiteral("malformed-report")));
    QVERIFY(!invalid.ready());
}

void DesktopTest::displayPreferencesAreBounded()
{
    UsageController controller({}, false);
    controller.setGlassOpacity(0);
    QCOMPARE(controller.glassOpacity(), 0.45);
    controller.setGlassOpacity(4);
    QCOMPARE(controller.glassOpacity(), 1.0);
    controller.setAccent(QColor(QStringLiteral("#83d9f2")));
    QCOMPARE(controller.accent().name(), QStringLiteral("#83d9f2"));
    controller.setCapsuleVisible(false);
    QVERIFY(!controller.capsuleVisible());
    controller.setRefreshInterval(300);
    controller.setRefreshInterval(13);
    QCOMPARE(controller.refreshInterval(), 300);
}

void DesktopTest::preferencesAreRestoredFromIsolatedSettings()
{
    QTemporaryDir temporary;
    QVERIFY(temporary.isValid());
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, temporary.path());
    QSettings::setPath(QSettings::IniFormat, QSettings::SystemScope, temporary.path());
    {
        UsageController settings({}, true);
        settings.setGlassOpacity(0.73);
        settings.setAccent(QColor(QStringLiteral("#ffd09d")));
        settings.setCapsuleVisible(false);
        settings.setRefreshInterval(0);
        settings.setReducedMotion(true);
    }
    UsageController restored({}, true);
    QCOMPARE(restored.glassOpacity(), 0.73);
    QCOMPARE(restored.accent().name(), QStringLiteral("#ffd09d"));
    QCOMPARE(restored.capsuleVisible(), false);
    QCOMPARE(restored.refreshInterval(), 0);
    QVERIFY(restored.reducedMotion());
}

void DesktopTest::positionsIslandOnTheTrayScreen()
{
    const QSize size(420, 460);
    const QRect primary(0, 0, 1920, 1040);
    QCOMPARE(UsageController::islandPosition(primary, QRect(1840, 1041, 36, 36), size),
             QPoint(1500, 571));
    const QRect secondary(-1600, 0, 1600, 900);
    QCOMPARE(UsageController::islandPosition(secondary, QRect(-1580, 0, 32, 28), size),
             QPoint(-1600, 38));
}

QTEST_GUILESS_MAIN(DesktopTest)
#include "tst_desktop.moc"
