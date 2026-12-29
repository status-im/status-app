.pragma library

function searchInput(item, searchPlaceholder) {
    if (item.placeholderText === searchPlaceholder)
        return item
    const kids = item.children || []
    for (let i = 0; i < kids.length; ++i) {
        const found = searchInput(kids[i], searchPlaceholder)
        if (found)
            return found
    }
    return null
}

function languageDelegate(testCase, dropdown, listView, code, searchPlaceholder) {
    const search = searchInput(dropdown.contentItem, searchPlaceholder)
    testCase.verify(!!search)
    search.text = code
    testCase.tryVerify(function() { return !!testCase.findChild(listView, "itemDelegate_" + code) })
    testCase.waitForRendering(listView)
    return testCase.findChild(listView, "itemDelegate_" + code)
}