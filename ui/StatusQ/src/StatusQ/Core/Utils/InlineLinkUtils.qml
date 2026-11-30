pragma Singleton

import QtQml

// Builds how a resolved inline link is shown: its one-line label and the
// icons placed in it. Shared by every place that shows inline links, so a
// link reads the same in a sent message and in the chat input.
QtObject {
    // link: { title, image?, emoji?, path?: [{ text, icon? }], trailingIcons?: [iconName | {image}] }
    // Avatar + title are followed by optional breadcrumb entries and end icons.
    //
    // Returns { text, offsets, icons }, or null without a title. offsets[i]
    // is the label position of icons[i], one of { emoji }, { avatar, name,
    // image }, { icon, filled? } or { image }.
    function definition(link) {
        if (!link?.title)
            return null
        let text = singleLine(link.title)
        const offsets = [0]
        const icons = [link.emoji ? {emoji: link.emoji}
                                 : {avatar: true, name: text, image: link.image || ""}]
        for (const part of link.path || []) {
            text += " › "
            if (part.icon) {
                offsets.push(text.length)
                icons.push({icon: part.icon})
            }
            text += singleLine(part.text)
        }
        const trailing = link.trailingIcons || []
        for (let i = 0; i < trailing.length; ++i) {
            text += i === 0 ? " › " : " "
            offsets.push(text.length)
            icons.push(typeof trailing[i] === "string" ? {icon: trailing[i], filled: true} : trailing[i])
        }
        return {text, offsets, icons}
    }

    function singleLine(text: string): string {
        return text.replace(/[\r\n\u2028\u2029]+/g, " ")
    }
}
