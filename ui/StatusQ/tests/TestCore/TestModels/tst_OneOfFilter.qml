import QtQuick
import QtTest

import SortFilterProxyModel

import StatusQ

Item {
    id: root

    Component {
        id: namesComponent

        QtObject {
            property alias caseSensitivity: filter.caseSensitivity

            readonly property SortFilterProxyModel model: SortFilterProxyModel {
                sourceModel: ListModel {
                    ListElement { name: "Alpha" }
                    ListElement { name: "alpha" }
                    ListElement { name: "beta" }
                }

                filters: OneOfFilter {
                    id: filter

                    roleName: "name"
                    array: ["alpha"]
                }
            }
        }
    }

    Component {
        id: separatorComponent

        QtObject {
            property alias caseSensitivity: filter.caseSensitivity
            readonly property OneOfFilter filterObject: filter

            readonly property SortFilterProxyModel model: SortFilterProxyModel {
                sourceModel: ListModel {
                    ListElement { name: "Alpha" }
                    ListElement { name: "alpha" }
                    ListElement { name: "Beta" }
                    ListElement { name: "beta" }
                    ListElement { name: "gamma" }
                }

                filters: OneOfFilter {
                    id: filter

                    roleName: "name"
                    array: "alpha:Beta"
                    separator: ":"
                }
            }
        }
    }

    TestCase {
        name: "OneOfFilter"

        function test_defaultIsCaseSensitive() {
            const obj = createTemporaryObject(namesComponent, root)
            verify(!!obj)

            compare(obj.caseSensitivity, Qt.CaseSensitive)
            compare(obj.model.count, 1)
            compare(obj.model.get(0, "name"), "alpha")
        }

        function test_caseInsensitiveMatchesEitherCase() {
            const obj = createTemporaryObject(namesComponent, root,
                                              {caseSensitivity: Qt.CaseInsensitive})
            verify(!!obj)

            compare(obj.model.count, 2)
            compare(obj.model.get(0, "name"), "Alpha")
            compare(obj.model.get(1, "name"), "alpha")
        }

        function test_changingCaseSensitivityRefilters() {
            const obj = createTemporaryObject(namesComponent, root)
            verify(!!obj)

            compare(obj.model.count, 1)
            obj.caseSensitivity = Qt.CaseInsensitive
            compare(obj.model.count, 2)
            obj.caseSensitivity = Qt.CaseSensitive
            compare(obj.model.count, 1)
            compare(obj.model.get(0, "name"), "alpha")
        }

        function test_separatorSplitsTheArray() {
            const obj = createTemporaryObject(separatorComponent, root)
            verify(!!obj)

            compare(obj.filterObject.actualArray.join("|"), "alpha|Beta")
            compare(obj.model.count, 2)
            compare(obj.model.get(0, "name"), "alpha")
            compare(obj.model.get(1, "name"), "Beta")

            obj.caseSensitivity = Qt.CaseInsensitive
            compare(obj.model.count, 4)
            compare(obj.model.get(0, "name"), "Alpha")
            compare(obj.model.get(3, "name"), "beta")
        }
    }
}
