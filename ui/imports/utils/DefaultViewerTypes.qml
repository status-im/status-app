pragma Singleton

import QtQuick

/// Names for the file types Status claims in "Open with"
/// (mobile/android/qt6/AndroidManifest.xml).
QtObject {
    /// The other ways a format is spelled, each with the one the rest goes by.
    readonly property var aliases: ({
        "image/x-ms-bmp": "image/bmp",
        "audio/mp3": "audio/mpeg",
        "audio/x-wav": "audio/wav",
        "audio/wave": "audio/wav",
        "audio/x-m4a": "audio/mp4",
    })

    /// One type for all the ways a format is spelled; "" for a type Status does not claim.
    function key(mimeType) {
        const type = String(mimeType ?? "").toLowerCase()
        const format = aliases[type] ?? type
        return name(format) ? format : ""
    }

    /// How the offer to open a type in Status names it; "" for any other type.
    function name(mimeType) {
        const type = String(mimeType ?? "").toLowerCase()
        switch (aliases[type] ?? type) {
        case "application/pdf": return qsTr("PDFs")
        case "image/png": return qsTr("PNG images")
        case "image/jpeg": return qsTr("JPEG images")
        case "image/gif": return qsTr("GIF images")
        case "image/webp": return qsTr("WebP images")
        case "image/bmp": return qsTr("BMP images")
        case "text/plain": return qsTr("text files")
        case "application/json": return qsTr("JSON files")
        case "audio/mpeg": return qsTr("MP3 audio")
        case "audio/wav": return qsTr("WAV audio")
        case "audio/webm": return qsTr("WebM audio")
        case "video/webm": return qsTr("WebM videos")
        case "video/mp4": return qsTr("MP4 videos")
        case "video/x-m4v": return qsTr("M4V videos")
        case "audio/mp4": return qsTr("M4A audio")
        case "audio/aac": return qsTr("AAC audio")
        default: return ""
        }
    }

    /// The formats among the types, each once, in order.
    function keys(mimeTypes) {
        const out = []
        for (const type of mimeTypes ?? []) {
            const k = key(type)
            if (k && !out.includes(k))
                out.push(k)
        }
        return out
    }
}
