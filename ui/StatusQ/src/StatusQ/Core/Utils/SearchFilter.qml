import SortFilterProxyModel

RegExpFilter {
    required property string searchPhrase

    pattern: syntax === RegExpFilter.FixedString ? searchPhrase : `*${searchPhrase}*`
    caseSensitivity: Qt.CaseInsensitive
    syntax: RegExpFilter.Wildcard
}
