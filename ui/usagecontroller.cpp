#include "usagecontroller.hpp"

#include <QCoreApplication>
#include <QGuiApplication>
#include <QLocale>
#include <QScreen>
#include <QWindow>

#include <algorithm>
#include <array>
#include <cmath>

namespace {
enum Role {
    Period = Qt::UserRole + 1,
    Harness,
    Model,
    Input,
    Output,
    Cached,
    Reasoning,
    Tools,
    Subagents
};

constexpr qsizetype maxOutputBytes = 32 * 1024 * 1024;
constexpr std::array<int, 6> intervals{0, 30, 60, 120, 300, 900};

bool validInterval(int seconds)
{
    return std::find(intervals.begin(), intervals.end(), seconds) != intervals.end();
}

bool validGroup(const QString &group)
{
    return group == QStringLiteral("day") || group == QStringLiteral("week")
        || group == QStringLiteral("month");
}

} // namespace

HistoryModel::HistoryModel(QObject *parent) : QAbstractListModel(parent) {}

int HistoryModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : static_cast<int>(m_visibleRows.size());
}

QVariant HistoryModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() < 0 || index.row() >= m_visibleRows.size())
        return {};
    const auto &row = m_rows[m_visibleRows[index.row()]];
    switch (role) {
    case Period: return row.period.toString(Qt::ISODate);
    case Harness: return row.harness.isEmpty() ? QStringLiteral("Unknown harness") : row.harness;
    case Model: return row.model.isEmpty() ? QStringLiteral("Unknown model") : row.model;
    default:
        if (role >= Input && role <= Subagents)
            return usage::countText(row.counts[static_cast<size_t>(role - Input)]);
        return {};
    }
}

QHash<int, QByteArray> HistoryModel::roleNames() const
{
    return {{Period, "periodText"}, {Harness, "harnessText"}, {Model, "modelText"},
            {Input, "inputText"}, {Output, "outputText"}, {Cached, "cachedText"},
            {Reasoning, "reasoningText"}, {Tools, "toolsText"}, {Subagents, "subagentsText"}};
}

void HistoryModel::setRows(const QVector<usage::Row> &rows)
{
    beginResetModel();
    m_rows = rows;
    rebuildVisibleRows();
    endResetModel();
    emit countChanged();
}

void HistoryModel::setFilter(const QString &filter)
{
    const auto trimmed = filter.trimmed();
    if (trimmed == m_filter)
        return;
    beginResetModel();
    m_filter = trimmed;
    rebuildVisibleRows();
    endResetModel();
    emit countChanged();
}

void HistoryModel::rebuildVisibleRows()
{
    m_visibleRows.clear();
    for (qsizetype index = 0; index < m_rows.size(); ++index) {
        const auto &row = m_rows[index];
        if (m_filter.isEmpty() || row.harness.contains(m_filter, Qt::CaseInsensitive)
            || row.model.contains(m_filter, Qt::CaseInsensitive)
            || row.period.toString(Qt::ISODate).contains(m_filter))
            m_visibleRows.append(index);
    }
}

UsageController::UsageController(QString backend, bool persistPreferences, QObject *parent)
    : QObject(parent),
      m_backend(std::move(backend)),
      m_overview(usage::summarize({}, QStringLiteral("day"))),
      m_daily(m_overview)
{
    if (persistPreferences) {
        m_settings = std::make_unique<QSettings>(
            QSettings::IniFormat, QSettings::UserScope, QStringLiteral("UsagEnlightening"),
            QStringLiteral("Desktop"));
        m_capsuleVisible = m_settings->value(QStringLiteral("capsule/visible"), true).toBool();
        const QColor savedColor(m_settings->value(QStringLiteral("appearance/accent"),
                                                  m_accent.name()).toString());
        if (savedColor.isValid())
            m_accent = savedColor;
        bool validOpacity = false;
        const auto opacity = m_settings->value(QStringLiteral("appearance/glassOpacity"),
                                              m_glassOpacity).toDouble(&validOpacity);
        if (validOpacity && std::isfinite(opacity))
            m_glassOpacity = std::clamp(opacity, 0.45, 1.0);
        const auto interval = m_settings->value(QStringLiteral("collection/intervalSeconds"),
                                                m_refreshInterval).toInt();
        if (validInterval(interval))
            m_refreshInterval = interval;
        m_reducedMotion = m_settings->value(QStringLiteral("appearance/reducedMotion"), false).toBool();
        if (m_refreshInterval > 0)
            m_autoRefresh.start(m_refreshInterval * 1000);
    }

    m_timeout.setSingleShot(true);
    m_timeout.setInterval(60'000);
    connect(&m_timeout, &QTimer::timeout, this, [this] {
        m_abortReason = QStringLiteral("The backend did not respond within 60 seconds.");
        m_process.kill();
    });
    connect(&m_autoRefresh, &QTimer::timeout, this, &UsageController::refresh);
    connect(&m_process, &QProcess::readyReadStandardOutput, this, &UsageController::readOutput);
    connect(&m_process, &QProcess::readyReadStandardError, this, [this] {
        m_process.readAllStandardError();
    });
    connect(&m_process, &QProcess::finished, this, &UsageController::finish);
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_abortReason = QStringLiteral("The usage backend could not be started.");
            finish(-1, QProcess::CrashExit);
        }
    });
}

UsageController::~UsageController()
{
    m_process.disconnect(this);
    if (m_process.state() != QProcess::NotRunning) {
        m_process.kill();
        m_process.waitForFinished(1000);
    }
}

QString UsageController::lastRefresh() const
{
    return m_lastRefresh.isValid() ? QLocale(QLocale::English).toString(m_lastRefresh, "MMM d, HH:mm")
                                   : QString{};
}

void UsageController::setTrayAvailable(bool available)
{
    if (m_trayAvailable != available) {
        m_trayAvailable = available;
        emit trayAvailableChanged();
    }
}

void UsageController::setGroup(const QString &group)
{
    if (!validGroup(group) || group == m_group)
        return;
    m_group = group;
    emit groupChanged();
    updateOverview();
    m_reportPending = true;
    startNext();
}

void UsageController::setCapsuleVisible(bool visible)
{
    if (visible == m_capsuleVisible)
        return;
    m_capsuleVisible = visible;
    storePreference(QStringLiteral("capsule/visible"), visible);
    emit preferencesChanged();
}

void UsageController::setAccent(const QColor &color)
{
    if (!color.isValid())
        return;
    const QColor opaque(color.red(), color.green(), color.blue());
    if (opaque == m_accent)
        return;
    m_accent = opaque;
    storePreference(QStringLiteral("appearance/accent"), m_accent.name());
    emit preferencesChanged();
}

void UsageController::setGlassOpacity(qreal opacity)
{
    if (!std::isfinite(opacity))
        return;
    const qreal bounded = std::clamp(opacity, 0.45, 1.0);
    if (qFuzzyCompare(bounded, m_glassOpacity))
        return;
    m_glassOpacity = bounded;
    storePreference(QStringLiteral("appearance/glassOpacity"), bounded);
    emit preferencesChanged();
}

void UsageController::setRefreshInterval(int seconds)
{
    if (!validInterval(seconds) || seconds == m_refreshInterval)
        return;
    m_refreshInterval = seconds;
    storePreference(QStringLiteral("collection/intervalSeconds"), seconds);
    m_autoRefresh.stop();
    if (m_settings && seconds > 0)
        m_autoRefresh.start(seconds * 1000);
    emit preferencesChanged();
}

void UsageController::setReducedMotion(bool enabled)
{
    if (enabled == m_reducedMotion)
        return;
    m_reducedMotion = enabled;
    storePreference(QStringLiteral("appearance/reducedMotion"), enabled);
    emit preferencesChanged();
}

void UsageController::acceptReport(const QString &group, const QVector<usage::Row> &rows)
{
    m_reports.insert(group, rows);
    if (group == m_group)
        updateOverview();
    if (group == QStringLiteral("day")) {
        m_daily = group == m_group ? m_overview : usage::summarize(rows, group);
        emit dailyChanged();
    }
}

void UsageController::refresh()
{
    if (m_busy && m_processRefresh)
        return;
    m_refreshPending = true;
    startNext();
}

void UsageController::filterHistory(const QString &query)
{
    m_history.setFilter(query);
}

void UsageController::quit()
{
    QCoreApplication::quit();
}

void UsageController::moveCapsule(QWindow *window)
{
    if (window)
        window->startSystemMove();
}

void UsageController::toggleIsland(QWindow *origin)
{
    requestIsland(origin ? origin->geometry() : QRect{});
}

QPoint UsageController::islandPosition(const QRect &area, const QRect &anchor, const QSize &size)
{
    constexpr int gap = 10;
    const int latestX = std::max(area.left(), area.right() - size.width() + 1);
    const int latestY = std::max(area.top(), area.bottom() - size.height() + 1);
    const int x = std::clamp(anchor.center().x() - size.width() / 2, area.left(), latestX);
    const int above = anchor.top() - size.height() - gap;
    const int y = above >= area.top() ? above : anchor.bottom() + gap + 1;
    return {x, std::clamp(y, area.top(), latestY)};
}

void UsageController::positionIsland(QWindow *window, const QRect &anchor)
{
    if (!window || !anchor.isValid() || QGuiApplication::platformName() != QStringLiteral("xcb"))
        return;
    auto *screen = QGuiApplication::screenAt(anchor.center());
    if (!screen)
        screen = QGuiApplication::primaryScreen();
    if (screen)
        window->setPosition(islandPosition(screen->availableGeometry(), anchor, window->size()));
}

void UsageController::activateWindow(QWindow *window)
{
    if (!window)
        return;
    const auto platform = QGuiApplication::platformName();
    if (platform == QStringLiteral("xcb"))
        window->raise();
    if (platform != QStringLiteral("offscreen") && platform != QStringLiteral("minimal"))
        window->requestActivate();
}

void UsageController::startNext()
{
    if (m_busy || (!m_refreshPending && !m_reportPending))
        return;

    m_processRefresh = m_refreshPending;
    m_processGroup = m_processRefresh ? QStringLiteral("day") : m_group;
    if (m_processRefresh)
        m_refreshPending = false;
    else
        m_reportPending = false;

    const auto method = m_processRefresh ? QStringLiteral("refresh") : QStringLiteral("report");
    if (m_backend.isEmpty()) {
        setError(QStringLiteral("Usage backend not found. Build the Rust CLI with cargo build, then reopen the app."));
        m_refreshPending = false;
        m_reportPending = false;
        return;
    }

    m_stdout.clear();
    m_abortReason.clear();
    m_busy = true;
    setError({});
    emit busyChanged();
    m_process.setProgram(m_backend);
    m_process.setArguments(m_processRefresh ? QStringList{method} : QStringList{method, m_processGroup});
    m_timeout.start();
    m_process.start(QIODevice::ReadOnly);
}

void UsageController::updateOverview()
{
    const auto rows = m_reports.value(m_group);
    m_overview = usage::summarize(rows, m_group);
    m_history.setRows(rows);
    emit dataChanged();
}

void UsageController::setError(const QString &error)
{
    if (error != m_error) {
        m_error = error;
        emit errorChanged();
    }
}

void UsageController::readOutput()
{
    const auto bytes = m_process.readAllStandardOutput();
    if (!m_abortReason.isEmpty())
        return;
    if (bytes.size() > maxOutputBytes - m_stdout.size()) {
        m_abortReason = QStringLiteral("The usage report exceeded the 32 MiB display limit.");
        m_process.kill();
        return;
    }
    m_stdout.append(bytes);
}

void UsageController::finish(int exitCode, QProcess::ExitStatus status)
{
    if (!m_busy)
        return;

    m_timeout.stop();
    readOutput();
    m_process.readAllStandardError();

    const auto report = m_abortReason.isEmpty() && exitCode == 0 && status == QProcess::NormalExit
        ? usage::parseReport(m_stdout) : std::nullopt;
    m_stdout.clear();
    if (report) {
        acceptReport(m_processGroup, *report);
        if (m_processRefresh) {
            m_lastRefresh = QDateTime::currentDateTime();
            emit lastRefreshChanged();
            m_reportPending = m_group != QStringLiteral("day");
        }
    } else if (!m_abortReason.isEmpty()) {
        setError(m_abortReason);
    } else if (status != QProcess::NormalExit) {
        setError(QStringLiteral("The usage backend stopped unexpectedly."));
    } else if (exitCode != 0) {
        setError(QStringLiteral("The usage backend exited with code %1. Check the CLI for details.")
                     .arg(exitCode));
    } else {
        setError(QStringLiteral("The backend returned an invalid usage report."));
    }

    m_busy = false;
    emit busyChanged();
    startNext();
}

void UsageController::storePreference(const QString &key, const QVariant &value)
{
    if (m_settings)
        m_settings->setValue(key, value);
}
