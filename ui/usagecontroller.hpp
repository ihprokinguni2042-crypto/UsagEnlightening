#pragma once

#include "report.hpp"

#include <QAbstractListModel>
#include <QColor>
#include <QDateTime>
#include <QHash>
#include <QProcess>
#include <QRect>
#include <QSettings>
#include <QTimer>

#include <memory>

class QWindow;

class HistoryModel final : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)

public:
    explicit HistoryModel(QObject *parent = nullptr);
    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    void setRows(const QVector<usage::Row> &rows);
    void setFilter(const QString &filter);

signals:
    void countChanged();

private:
    void rebuildVisibleRows();

    QVector<usage::Row> m_rows;
    QVector<qsizetype> m_visibleRows;
    QString m_filter;
};

class UsageController final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(HistoryModel *history READ history CONSTANT)
    Q_PROPERTY(QVariantMap overview READ overview NOTIFY dataChanged)
    Q_PROPERTY(QVariantMap daily READ daily NOTIFY dailyChanged)
    Q_PROPERTY(QString group READ group WRITE setGroup NOTIFY groupChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY dataChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
    Q_PROPERTY(QString lastRefresh READ lastRefresh NOTIFY lastRefreshChanged)
    Q_PROPERTY(bool trayAvailable READ trayAvailable NOTIFY trayAvailableChanged)
    Q_PROPERTY(bool startDashboard READ startDashboard CONSTANT)
    Q_PROPERTY(bool capsuleVisible READ capsuleVisible WRITE setCapsuleVisible NOTIFY preferencesChanged)
    Q_PROPERTY(QColor accent READ accent WRITE setAccent NOTIFY preferencesChanged)
    Q_PROPERTY(qreal glassOpacity READ glassOpacity WRITE setGlassOpacity NOTIFY preferencesChanged)
    Q_PROPERTY(int refreshInterval READ refreshInterval WRITE setRefreshInterval NOTIFY preferencesChanged)
    Q_PROPERTY(bool reducedMotion READ reducedMotion WRITE setReducedMotion NOTIFY preferencesChanged)

public:
    explicit UsageController(QString backend, bool persistPreferences = true, QObject *parent = nullptr);
    ~UsageController() override;

    HistoryModel *history() { return &m_history; }
    QVariantMap overview() const { return m_overview; }
    QVariantMap daily() const { return m_daily; }
    QString group() const { return m_group; }
    bool ready() const { return m_reports.contains(m_group); }
    bool busy() const { return m_busy; }
    QString error() const { return m_error; }
    QString lastRefresh() const;
    bool trayAvailable() const { return m_trayAvailable; }
    bool startDashboard() const { return m_startDashboard; }
    bool capsuleVisible() const { return m_capsuleVisible; }
    QColor accent() const { return m_accent; }
    qreal glassOpacity() const { return m_glassOpacity; }
    int refreshInterval() const { return m_refreshInterval; }
    bool reducedMotion() const { return m_reducedMotion; }
    void setStartDashboard(bool start) { m_startDashboard = start; }
    void setTrayAvailable(bool available);
    void setGroup(const QString &group);
    void setCapsuleVisible(bool visible);
    void setAccent(const QColor &color);
    void setGlassOpacity(qreal opacity);
    void setRefreshInterval(int seconds);
    void setReducedMotion(bool enabled);
    void requestIsland(const QRect &anchor) { emit islandRequested(anchor); }
    static QPoint islandPosition(const QRect &area, const QRect &anchor, const QSize &size);
    void acceptReport(const QString &group, const QVector<usage::Row> &rows);

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void filterHistory(const QString &query);
    Q_INVOKABLE void showDashboard() { emit dashboardRequested(); }
    Q_INVOKABLE void quit();
    Q_INVOKABLE void moveCapsule(QWindow *window);
    Q_INVOKABLE void toggleIsland(QWindow *origin);
    Q_INVOKABLE void positionIsland(QWindow *window, const QRect &anchor);
    Q_INVOKABLE void activateWindow(QWindow *window);

signals:
    void dataChanged();
    void dailyChanged();
    void groupChanged();
    void busyChanged();
    void errorChanged();
    void lastRefreshChanged();
    void trayAvailableChanged();
    void preferencesChanged();
    void dashboardRequested();
    void islandRequested(const QRect &anchor);

private:
    void startNext();
    void updateOverview();
    void setError(const QString &error);
    void readOutput();
    void finish(int exitCode, QProcess::ExitStatus status);
    void storePreference(const QString &key, const QVariant &value);

    const QString m_backend;
    QProcess m_process;
    QTimer m_timeout;
    QTimer m_autoRefresh;
    HistoryModel m_history;
    std::unique_ptr<QSettings> m_settings;
    QHash<QString, QVector<usage::Row>> m_reports;
    QVariantMap m_overview;
    QVariantMap m_daily;
    QByteArray m_stdout;
    QDateTime m_lastRefresh;
    QString m_group = QStringLiteral("day");
    QString m_error;
    QString m_abortReason;
    QString m_processGroup;
    bool m_processRefresh = false;
    bool m_refreshPending = false;
    bool m_reportPending = false;
    bool m_busy = false;
    bool m_trayAvailable = false;
    bool m_startDashboard = true;
    bool m_capsuleVisible = true;
    QColor m_accent{QStringLiteral("#bb8dff")};
    qreal m_glassOpacity = 0.72;
    bool m_reducedMotion = false;
    int m_refreshInterval = 60;
};
