import QtQuick

import utils

ListModel {
    ListElement {
        address: "0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2"
        valid: true
    }
    ListElement {
        address: "0xc02aaa39b223fe8d0a0e5c4f27ead9083c756ccx"
        valid: false
    }

    function addAddresses(addresses) {
        const existing = new Set()

        for (let i = 0; i < count; i++)
            existing.add(get(i).address)

        addresses.forEach(address => {
            if (existing.has(address))
                return

            existing.add(address)
            append({ valid: Utils.isValidAddress(address), address })
        })
    }
}
