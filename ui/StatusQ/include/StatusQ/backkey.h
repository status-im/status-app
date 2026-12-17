#pragma once

class QQuickWindow;

// Delivers a Back key press to the window, as Android does for its back gesture.
// Qt popups close on Key_Back only on Android, so a focused popup gets Key_Escape.
void sendBackKey(QQuickWindow *window);
