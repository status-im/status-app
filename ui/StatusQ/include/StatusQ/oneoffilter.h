#pragma once

#include <filters/rolefilter.h>

#include <QVariant>

class OneOfFilter : public qqsfpm::RoleFilter
{
    Q_OBJECT

    Q_PROPERTY(QVariant array READ array WRITE setArray NOTIFY paramsChanged FINAL REQUIRED)
    Q_PROPERTY(QString separator READ separator WRITE setSeparator NOTIFY paramsChanged FINAL)
    Q_PROPERTY(Qt::CaseSensitivity caseSensitivity READ caseSensitivity WRITE setCaseSensitivity NOTIFY caseSensitivityChanged)
    Q_PROPERTY(QStringList actualArray READ actualArray NOTIFY actualArrayChanged FINAL)

public:
    explicit OneOfFilter(QObject *parent = nullptr);

protected:
    bool filterRow(const QModelIndex& sourceIndex, const qqsfpm::QQmlSortFilterProxyModel& proxyModel) const override;
    void proxyModelCompleted(const qqsfpm::QQmlSortFilterProxyModel& proxyModel) override;

signals:
    void paramsChanged();
    void actualArrayChanged();

    void caseSensitivityChanged();

private:
    QVariant m_array;
    QVariant array() const;
    void setArray(const QVariant &newArray);

    QString m_separator;
    QString separator() const;
    void setSeparator(const QString &newSeparator);

    Qt::CaseSensitivity m_caseSensitivity{Qt::CaseSensitive};
    Qt::CaseSensitivity caseSensitivity() const;
    void setCaseSensitivity(Qt::CaseSensitivity newCaseSensitivity);

    QStringList m_actualArray;
    QStringList actualArray() const;
    void updateActualArray();
};
