"use strict";

// Clear reinjection guards when user script runs again on same-URL reload
try {
    delete window.__STATUS_ETHEREUM_INJECTOR_INIT__;
    delete window.__STATUS_QWEBCHANNEL_CONNECTED__;
} catch (e) {}

// Ethereum Injector - Initializes QWebChannel and sets up the Ethereum provider
// This script handles the connection between the page and the Status wallet

function initializeWebChannel() {
    if (typeof qt !== 'undefined' && qt.webChannelTransport) {
        try {
            const channel = window.__STATUS_WEB_CHANNEL__;
            if (channel) {
                // The scripts run again in this page, with a new transport. The channel goes on with it.
                const listener = channel.transport.onmessage;
                channel.transport = qt.webChannelTransport;
                channel.transport.onmessage = listener;
            } else {
                window.__STATUS_WEB_CHANNEL__ = new QWebChannel(qt.webChannelTransport, setupEthereumProvider);
            }
            return true;
        } catch (error) {
            console.error("[Ethereum Injector] Error initializing WebChannel:", error);
            return false;
        }
    }

    return false;
}

function setupEthereumProvider(channel) {
    window.ethereumProvider = channel.objects.ethereumProvider; // Eip1193ProviderAdapter.qml

    if (!window.ethereumProvider) {
        console.error("[Ethereum Injector] ethereumProvider not found in channel.objects");
        return;
    }

    // Connect the EIP-1193 js wrapper with retry (script order not guaranteed)
    (function attach(retries) {
        if (typeof EthereumWrapper !== 'undefined') {
            EthereumWrapper.attach(window.ethereumProvider);
        } else if (retries) {
            setTimeout(attach, 50, retries - 1);
        }
    })(30);
}

// Retry mechanism with exponential backoff
// This handles the race condition where bootstrap_page.js may not have executed yet
(function retry(retries, initialized) {
    initialized = initialized || initializeWebChannel();
    initialized || retries && setTimeout(retry, 50 * Math.min(31 - retries, 5), retries - 1, initialized);
})(30);

// Also listen for the ready event from bootstrap_page.js
window.addEventListener('qtWebChannelReady', initializeWebChannel, { once: true });
