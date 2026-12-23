.pragma library

// Name shown when opening a token holder's messages.
function memberMessageDisplayName(preferredName, holderName, aliasResolved) {
    return preferredName || holderName || aliasResolved
}
