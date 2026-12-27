#include "report.hpp"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QMap>

#include <algorithm>
#include <limits>
#include <tuple>

namespace usage {
namespace {

const std::array<QString, MetricCount> keys = {
    QStringLiteral("input"), QStringLiteral("output"), QStringLiteral("cached"),
    QStringLiteral("reasoning"), QStringLiteral("tools"), QStringLiteral("subagents")
};
const auto displayLocale = QLocale(QLocale::English);

struct Sum {
    quint64 knownTotal = 0;
    bool hasValue = false;
    bool partial = false;
    bool overflow = false;

    void add(const std::optional<quint64> &value)
    {
        if (!value) {
            partial = true;
            return;
        }
        hasValue = true;
        if (*value > std::numeric_limits<quint64>::max() - knownTotal) {
            overflow = true;
            return;
        }
        knownTotal += *value;
    }

    QString text() const
    {
        if (overflow)
            return QStringLiteral("—");
        const QString display = countText(hasValue ? std::optional{knownTotal} : std::nullopt);
        return partial && hasValue ? QStringLiteral("≥%1").arg(display) : display;
    }

    QVariantMap metric() const
    {
        QString coverage;
        if (overflow)
            coverage = QStringLiteral("Outside display range");
        else if (!hasValue)
            coverage = QStringLiteral("Unavailable");
        else if (partial)
            coverage = QStringLiteral("Partially reported");
        else
            coverage = QStringLiteral("Reported");
        return {{QStringLiteral("text"), text()}, {QStringLiteral("coverage"), coverage}};
    }
};

using Totals = std::array<Sum, MetricCount>;

void addRow(Totals &totals, const Row &row)
{
    for (size_t index = 0; index < totals.size(); ++index)
        totals[index].add(row.counts[index]);
}

Sum combined(const Totals &totals)
{
    Sum sum;
    for (const auto index : {Input, Output}) {
        const auto &metric = totals[index];
        sum.add(metric.hasValue ? std::optional{metric.knownTotal} : std::nullopt);
        sum.partial |= metric.partial;
        sum.overflow |= metric.overflow;
    }
    return sum;
}

double magnitude(const Sum &sum)
{
    return sum.overflow ? 0.0 : static_cast<double>(sum.knownTotal);
}

auto rank(const Sum &sum)
{
    return std::pair{sum.hasValue && !sum.overflow, sum.knownTotal};
}

QString harnessLabel(const QString &harness)
{
    static const QMap<QString, QString> labels{
        {QStringLiteral("codex"), QStringLiteral("Codex")},
        {QStringLiteral("claude-code"), QStringLiteral("Claude Code")},
        {QStringLiteral("gemini-cli"), QStringLiteral("Gemini CLI")},
        {QStringLiteral("opencode"), QStringLiteral("OpenCode")},
        {QStringLiteral("aider"), QStringLiteral("Aider")}
    };
    return harness.isEmpty() ? QStringLiteral("Unknown harness") : labels.value(harness, harness);
}

QVariantList breakdown(const QMap<QString, Totals> &groups)
{
    QVector<std::pair<QString, Sum>> ranked;
    ranked.reserve(groups.size());
    for (auto item = groups.cbegin(); item != groups.cend(); ++item)
        ranked.append({item.key(), combined(item.value())});

    std::stable_sort(ranked.begin(), ranked.end(), [](const auto &left, const auto &right) {
        return rank(left.second) > rank(right.second);
    });

    QVariantList result;
    const double max = ranked.isEmpty() ? 0.0 : magnitude(ranked.front().second);
    for (const auto &[name, total] : ranked) {
        result.append(QVariantMap{
            {QStringLiteral("label"), name},
            {QStringLiteral("count"), total.text()},
            {QStringLiteral("ratio"), max > 0.0 ? magnitude(total) / max : 0.0}
        });
    }
    return result;
}

using HarnessModel = std::pair<QString, QString>;

QVariantList pairBreakdown(const QMap<HarnessModel, Totals> &groups)
{
    struct Entry {
        HarnessModel name;
        Totals counts;
        Sum total;
    };

    QVector<Entry> ranked;
    ranked.reserve(groups.size());
    for (auto item = groups.cbegin(); item != groups.cend(); ++item)
        ranked.append({item.key(), item.value(), combined(item.value())});
    std::stable_sort(ranked.begin(), ranked.end(), [](const auto &left, const auto &right) {
        return rank(left.total) > rank(right.total);
    });

    const double max = ranked.isEmpty() ? 0.0 : magnitude(ranked.front().total);
    QVariantList result;
    for (const auto &entry : ranked) {
        const bool plottable = max > 0.0 && !entry.total.overflow;
        result.append(QVariantMap{
            {QStringLiteral("harness"), entry.name.first},
            {QStringLiteral("model"), entry.name.second},
            {QStringLiteral("count"), entry.total.text()},
            {QStringLiteral("input"), entry.counts[Input].text()},
            {QStringLiteral("output"), entry.counts[Output].text()},
            {QStringLiteral("inputRatio"), plottable ? magnitude(entry.counts[Input]) / max : 0.0},
            {QStringLiteral("outputRatio"), plottable ? magnitude(entry.counts[Output]) / max : 0.0}
        });
    }
    return result;
}

QVariantList timeline(const QMap<QDate, Totals> &periods, const QString &group)
{
    QVariantList result;
    if (periods.isEmpty())
        return result;

    const QDate latest = periods.lastKey();
    const bool month = group == QStringLiteral("month");
    const bool day = group == QStringLiteral("day");
    const int bucketCount = day ? 14 : 12;
    const auto dateAt = [&](int offset) {
        return month ? latest.addMonths(offset) : latest.addDays(offset * (day ? 1 : 7));
    };

    double max = 0.0;
    for (int offset = 1 - bucketCount; offset <= 0; ++offset)
        max = std::max(max, magnitude(combined(periods.value(dateAt(offset)))));

    for (int offset = 1 - bucketCount; offset <= 0; ++offset) {
        const QDate date = dateAt(offset);
        const auto item = periods.constFind(date);
        const bool present = item != periods.cend();
        const Totals totals = present ? item.value() : Totals{};
        const auto total = combined(totals);
        const bool plottable = max > 0.0 && !total.overflow;
        result.append(QVariantMap{
            {QStringLiteral("label"), displayLocale.toString(date, month ? "MMM yy" : "MMM d")},
            {QStringLiteral("date"), date.toString(Qt::ISODate)},
            {QStringLiteral("input"), totals[Input].text()},
            {QStringLiteral("output"), totals[Output].text()},
            {QStringLiteral("inputRatio"), plottable ? magnitude(totals[Input]) / max : 0.0},
            {QStringLiteral("outputRatio"), plottable ? magnitude(totals[Output]) / max : 0.0},
            {QStringLiteral("present"), present},
            {QStringLiteral("partial"), total.partial || total.overflow}
        });
    }
    return result;
}

} // namespace

std::optional<QVector<Row>> parseReport(const QByteArray &json)
{
    const auto envelope = QJsonDocument::fromJson(json);
    if (!envelope.isObject())
        return std::nullopt;
    const auto rows = envelope.object().value(QStringLiteral("rows"));
    if (!rows.isArray())
        return std::nullopt;

    QVector<Row> report;
    const auto array = rows.toArray();
    report.reserve(array.size());
    for (const auto &value : array) {
        if (!value.isObject())
            return std::nullopt;
        const auto object = value.toObject();
        const auto date = object.value(QStringLiteral("period")).toString();
        Row row{};
        row.period = QDate::fromString(date, Qt::ISODate);
        const auto harness = object.value(QStringLiteral("harness"));
        const auto model = object.value(QStringLiteral("model"));
        if (!row.period.isValid() || row.period.toString(Qt::ISODate) != date
            || !harness.isString() || (!model.isString() && !model.isNull()))
            return std::nullopt;
        row.harness = harness.toString();
        row.model = model.toString();

        for (size_t index = 0; index < keys.size(); ++index) {
            const auto count = object.value(keys[index]);
            if (count.isNull() || count.isUndefined())
                continue;
            const auto integer = count.toInteger(-1);
            if (integer < 0)
                return std::nullopt;
            row.counts[index] = static_cast<quint64>(integer);
        }
        report.append(std::move(row));
    }

    std::stable_sort(report.begin(), report.end(), [](const auto &left, const auto &right) {
        if (left.period != right.period)
            return left.period > right.period;
        return std::tie(left.harness, left.model) < std::tie(right.harness, right.model);
    });
    return report;
}

QVariantMap summarize(const QVector<Row> &rows, const QString &group)
{
    QMap<QDate, Totals> periods;
    QMap<QString, Totals> harnesses;
    QMap<QString, Totals> models;
    QMap<HarnessModel, Totals> pairs;
    const QDate latest = rows.isEmpty() ? QDate{} : rows.front().period;
    for (const auto &row : rows) {
        addRow(periods[row.period], row);
        if (row.period == latest) {
            const auto harness = harnessLabel(row.harness);
            const auto model = row.model.isEmpty() ? QStringLiteral("Unknown model") : row.model;
            addRow(harnesses[harness], row);
            addRow(models[model], row);
            addRow(pairs[{harness, model}], row);
        }
    }

    const Totals latestTotals = periods.value(latest);
    QVariantMap result;
    for (size_t index = 0; index < keys.size(); ++index)
        result.insert(keys[index], latestTotals[index].metric());

    const double max = std::max(magnitude(latestTotals[Input]), magnitude(latestTotals[Output]));
    result.insert(QStringLiteral("capsuleInput"), max > 0.0 ? magnitude(latestTotals[Input]) / max : 0.0);
    result.insert(QStringLiteral("capsuleOutput"), max > 0.0 ? magnitude(latestTotals[Output]) / max : 0.0);
    result.insert(QStringLiteral("total"), combined(latestTotals).text());
    result.insert(QStringLiteral("date"), displayLocale.toString(latest, "MMM d, yyyy"));
    result.insert(QStringLiteral("isoDate"), latest.toString(Qt::ISODate));
    result.insert(QStringLiteral("timeline"), timeline(periods, group));
    result.insert(QStringLiteral("harnesses"), breakdown(harnesses));
    result.insert(QStringLiteral("models"), breakdown(models));
    result.insert(QStringLiteral("pairs"), pairBreakdown(pairs));
    return result;
}

QString countText(const std::optional<quint64> &value)
{
    return value ? displayLocale.toString(*value) : QStringLiteral("—");
}

} // namespace usage
