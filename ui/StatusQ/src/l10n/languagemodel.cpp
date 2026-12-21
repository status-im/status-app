#include "languagemodel.h"

#include <QLocale>

using namespace Qt::Literals::StringLiterals;

LanguageModel::LanguageModel(QObject* parent) : QAbstractListModel(parent)
{
}

LanguageModel::LanguageModel(const QStringList &languageCodes, QObject *parent)
    : QAbstractListModel(parent), m_languageCodes(languageCodes)
{
    rebuildModel();
}

int LanguageModel::rowCount(const QModelIndex& parent) const { return m_data.size(); }

QHash<int, QByteArray> LanguageModel::roleNames() const
{
    static const QHash<int, QByteArray> roles{
        {CodeRole, "code"_ba},
        {NameRole, "name"_ba},
        {NativeNameRole, "nativeName"_ba},
        {SortNameRole, "sortName"_ba},
        {FullIsoCode, "fullIsoCode"_ba},
    };

    return roles;
}

QVariant LanguageModel::data(const QModelIndex& index, int role) const
{
    if (!checkIndex(index,
                    QAbstractItemModel::CheckIndexOption::IndexIsValid |
                        QAbstractItemModel::CheckIndexOption::ParentIsInvalid))
        return {};

    const auto& language = m_data.at(index.row());

    switch (static_cast<LanguageDataRoles>(role)) {
    case CodeRole:
        return language.code;
    case FullIsoCode:
        return language.fullIsoCode;
    case NameRole:
        return language.name;
    case NativeNameRole:
        return language.nativeName;
    case SortNameRole:
        return language.sortName;
    }
    return {};
}

QStringList LanguageModel::languageCodes() const
{
    return m_languageCodes;
}

void LanguageModel::setLanguageCodes(const QStringList &newLanguageCodes)
{
    if (m_languageCodes == newLanguageCodes)
        return;
    m_languageCodes = newLanguageCodes;
    emit languageCodesChanged();

    rebuildModel();
}

void LanguageModel::rebuildModel()
{
    beginResetModel();
    m_data.clear();
    m_data.reserve(m_languageCodes.size());

    // build the model
    for (const auto& langCode: std::as_const(m_languageCodes)) {
        QLocale loc(langCode);
        if (loc == QLocale::c()) // invalid
            continue;

        LanguageData data;
        data.code = langCode; // just the translation language, e.g. "fr"
        data.fullIsoCode = loc.name(); // including country, e.g. "fr_CA"
        data.name = QLocale::languageToString(loc.language()); // english language name, e.g. "French" for "fr"

        if (data.code == "en"_L1)
            data.nativeName = data.name; // just "English"
        else if (data.code == "pt_BR"_L1) // differentiate between "pt" and "pt_BR"
            data.nativeName = u"português brasileiro"_s;
        else if (data.code == "es"_L1) // make the "español de España" country neutral
            data.nativeName = u"español"_s;
        else if (loc.language() == QLocale::Serbian) {
            if (loc.script() == QLocale::LatinScript) {
                data.nativeName = u"srpski (latinica)"_s;
            } else {
                data.nativeName = u"српски (ћирилица)"_s;
                data.sortName = u"srpski (ćirilica)"_s; // sort and search it by its Latin spelling
            }
        } else
            data.nativeName = loc.nativeLanguageName(); // native language name, e.g. "français" for "fr" or "français canadien" for "fr_CA"

        if (data.sortName.isEmpty())
            data.sortName = data.nativeName;

        m_data.append(data);
    }
    endResetModel();
}
