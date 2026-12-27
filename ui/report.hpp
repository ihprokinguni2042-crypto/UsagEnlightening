#pragma once

#include <QByteArray>
#include <QDate>
#include <QString>
#include <QVariantMap>
#include <QVector>

#include <array>
#include <optional>

namespace usage {

enum Metric { Input, Output, Cached, Reasoning, Tools, Subagents, MetricCount };

struct Row {
    QDate period;
    QString harness;
    QString model;
    std::array<std::optional<quint64>, MetricCount> counts;
};

std::optional<QVector<Row>> parseReport(const QByteArray &json);
QVariantMap summarize(const QVector<Row> &rows, const QString &group);
QString countText(const std::optional<quint64> &value);

} // namespace usage
