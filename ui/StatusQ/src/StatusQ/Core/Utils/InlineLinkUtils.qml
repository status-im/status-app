pragma Singleton

import QtQml

// Builds how a resolved inline link is shown: its one-line label and the
// icons placed in it. Shared by every place that shows inline links, so a
// link reads the same in a sent message and in the chat input.
QtObject {
    id: root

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

    // URL -> definition() of each resolved link in `links` (URL -> link)
    // that can be shown inline.
    function definitions(links) {
        const result = {}
        for (const url of Object.keys(links ?? {})) {
            const definition = root.definition(links[url])
            if (definition)
                result[url] = definition
        }
        return result
    }

    // `sourceSegments` with each bare link that has a definition in
    // `definitions` shown as its label, styled as a mention. The label keeps
    // the URL for copying, and inlineIconOffsets places the icons in it.
    function segments(sourceSegments, definitions) {
        if (!Object.keys(definitions).length)
            return sourceSegments
        return sourceSegments.map(segment => {
            const definition = definitions[segment.href]
            if (!segment.href || !definition || segment.explicitLink || segment.code || segment.codeBlock)
                return segment
            return Object.assign({}, segment, {
                text: definition.text,
                copyText: segment.href,
                inlineIconOffsets: definition.offsets,
                mention: true,
                bold: true,
                underline: false
            })
        })
    }

    function singleLine(text: string): string {
        return text.replace(/[\r\n\u2028\u2029]+/g, " ")
    }
}
