"use strict";

// IIFE start (https://developer.mozilla.org/ru/docs/Glossary/IIFE)
var EthereumWrapper = (function() {
    // Keep the provider the page already has when the scripts run twice in a document
    if (window.__ETHEREUM_WRAPPER_INSTANCE__) {
        return window.__ETHEREUM_WRAPPER_INSTANCE__;
    }
    
    // Manages EIP-1193 provider wrapper around Qml ethereum object (EIP1193ProviderAdapter.qml)
    class EthereumProvider extends EventTarget {
        constructor() {
            super();

            this.listeners = new Map(); // event -> Set<handler>
            this._signalHandlers = new Map(); // eventName -> handler (for disconnect on unload)
            this.nativeEthereum = null; // set by attach()
            // Per-instance counter avoids requestId collisions between frames/tabs.
            this.requestIdCounter = Math.floor(Math.random() * 1000000000) + 1;
            this.pendingRequests = new Map(); // requestId -> { resolve, reject, timestamp }
            this.requestTimeout = 600000; // 10min timeout for pending requests. (nim side has it's own timeouts)
            this.timeoutCheckInterval = 10000;
            this.attachTimeout = 30000; // 30s for the web channel to answer

            this._expectAttach();
            
            // Setup page unload handler
            this._setupPageUnloadHandler();
            this._startTimeoutChecker();
            
            // Set up EIP-1193 properties
            this.isStatus = true;
            this.isMetaMask = false;
            this.chainId = null;  // Will be set on first eth_chainId request or providerStateChanged event
            this.networkVersion = null;  // decimal string format (deprecated)
            this.selectedAddress = null;  // current active address
            this._connected = false;
        }

        // Requests made before attach() wait for it, but not forever
        _expectAttach() {
            this._attached = new Promise((resolve, reject) => {
                this._resolveAttached = resolve;
                setTimeout(reject, this.attachTimeout, { code: 4900, message: 'Provider disconnected' });
            });
            this._attached.catch(() => {});
        }

        // Called with the QML object once the web channel has answered
        attach(nativeEthereum) {
            this.nativeEthereum = nativeEthereum;
            this._wireSignals();

            this.isStatus = nativeEthereum.isStatus !== undefined ? nativeEthereum.isStatus : this.isStatus;
            this.isMetaMask = nativeEthereum.isMetaMask !== undefined ? nativeEthereum.isMetaMask : this.isMetaMask;
            this._resolveAttached();
        }

        _connectSignal(eventName, handler) {
            const event = this.nativeEthereum[eventName];
            if (event && event.connect) {
                event.connect(handler);
                this._signalHandlers.set(eventName, handler);
                return true;
            }
            return false;
        }

        _disconnectAllSignals() {
            for (const [eventName, handler] of this._signalHandlers.entries()) {
                const event = this.nativeEthereum[eventName];
                if (event && event.disconnect) {
                    try {
                        event.disconnect(handler);
                    } catch (e) {
                        console.error("[Ethereum Wrapper] Error disconnecting signal:", eventName, e);
                    }
                }
            }
            this._signalHandlers.clear();
        }

        _rejectRequests(requestsToReject, deleteFromPending = false) {
            for (const [requestId, entry, error] of requestsToReject) {
                try {
                    entry.reject(error);
                } catch (e) {
                    console.error('[Ethereum Wrapper] Error rejecting request:', e);
                }
                if (deleteFromPending) {
                    this.pendingRequests.delete(requestId);
                }
            }
        }

        _rejectAllPendingRequests(error) {
            const requestsToReject = Array.from(this.pendingRequests.entries())
                .map(([requestId, entry]) => [requestId, entry, error]);
            this.pendingRequests.clear();
            this._rejectRequests(requestsToReject, false);
        }

        _checkTimedOutRequests() {
            const now = Date.now();
            const timedOutRequests = [];
            
            for (const [requestId, entry] of this.pendingRequests.entries()) {
                if (now - entry.timestamp > this.requestTimeout) {
                    timedOutRequests.push([
                        requestId, 
                        entry, 
                        {
                            code: -32603,
                            message: `Request timed out after ${this.requestTimeout}ms`
                        }
                    ]);
                }
            }
            
            if (timedOutRequests.length > 0) {
                console.warn('[Ethereum Wrapper] Found', timedOutRequests.length, 'timed out requests');
                this._rejectRequests(timedOutRequests, true);
            }
        }

        _startTimeoutChecker() {
            if (this.timeoutCheckIntervalId) {
                return;
            }
            
            this.timeoutCheckIntervalId = setInterval(() => {
                if (this.pendingRequests.size > 0) {
                    this._checkTimedOutRequests();
                }
            }, this.timeoutCheckInterval);
        }

        _stopTimeoutChecker() {
            if (this.timeoutCheckIntervalId) {
                clearInterval(this.timeoutCheckIntervalId);
                this.timeoutCheckIntervalId = null;
            }
        }

        _setupPageUnloadHandler() {
            window.addEventListener('beforeunload', () => {
                this._stopTimeoutChecker();
                this._disconnectAllSignals();
                this._rejectAllPendingRequests({
                    code: -32603,
                    message: 'Page is being unloaded'
                });
            });
        }

        _wireSignals() {
            this._connectSignal('connectEvent', (info) => {
                this._emit('connect', info);
            });

            this._connectSignal('disconnectEvent', (error) => {
                this._rejectAllPendingRequests({
                    code: 4900,
                    message: 'Provider disconnected'
                });
                
                this._emit('disconnect', error);
            });

            this._connectSignal('messageEvent', (message) => {
                this._emit('message', message);
            });

            this._connectSignal('chainChangedEvent', (chainId) => {
                this._emit('chainChanged', chainId);
            });

            this._connectSignal('accountsChangedEvent', (accounts) => {
                this._emit('accountsChanged', accounts);
            });

            // Provider state changed - update all properties at once
            this._connectSignal('providerStateChanged', () => {
                this.isStatus = this.nativeEthereum.isStatus !== undefined ? this.nativeEthereum.isStatus : this.isStatus;
                this.isMetaMask = this.nativeEthereum.isMetaMask !== undefined ? this.nativeEthereum.isMetaMask : this.isMetaMask;
                this.chainId = this.nativeEthereum.chainId || this.chainId;
                this.networkVersion = this.nativeEthereum.networkVersion || this.networkVersion;
                this.selectedAddress = this.nativeEthereum.selectedAddress || null;
                this._connected = this.nativeEthereum.connected !== undefined ? this.nativeEthereum.connected : this._connected;
            });

            // Handle async RPC responses
            this._connectSignal('requestCompletedEvent', this.handleRequestCompleted.bind(this));
        }

        _emit(event, ...args) {
            const set = this.listeners.get(event);
            if (!set) return;
            for (const handler of set) {
                try { 
                    handler(...args); 
                } catch (e) { 
                    console.error("[Ethereum Wrapper] handler error", e); 
                }
            }
        }

        isConnected() {
            return this._connected;
        }

        request(args) {
            if (!args || typeof args !== 'object' || !args.method) {
                return Promise.reject({
                    code: -32602,
                    message: 'Invalid params: missing method'
                });
            }
            if (this.nativeEthereum) {
                return this._send(args);
            }
            // The page may change its object while the request waits
            return new Promise(resolve => resolve(JSON.parse(JSON.stringify(args))))
                .then(copy => this._attached.then(() => this._send(copy)));
        }

        _send(args) {
            const requestId = this.requestIdCounter++;
            const payload = Object.assign({}, args, { requestId });
            
            return new Promise((resolve, reject) => {
                this.pendingRequests.set(requestId, { 
                    resolve, 
                    reject, 
                    method: args.method,
                    timestamp: Date.now()
                });
                
                try {
                    const nativeResp = this.nativeEthereum.request(payload);
                    
                    if (nativeResp && typeof nativeResp === 'string') {
                        try {
                            const parsedResp = JSON.parse(nativeResp);
                            if (parsedResp?.error) {
                                this.pendingRequests.delete(requestId);
                                reject(parsedResp.error);
                                return;
                            }
                        } catch (e) {}
                    }
                } catch (e) {
                    // Only catch synchronous exceptions (e.g., invalid payload)
                    this.pendingRequests.delete(requestId);
                    reject(e);
                }
            });
        }

        // Method for backward compatibility with older dApps
        enable() {
            return this.request({ method: 'eth_requestAccounts' });
        }

        _processResponse(resp, method, entry) {
            if (resp && typeof resp === 'string') {
                try {
                    const parsed = JSON.parse(resp);
                    resp = parsed;
                } catch (e) {
                    entry.resolve(resp);
                    return;
                }
            }
            
            if (resp && resp.error) {
                entry.reject(resp.error);
            } else if (resp && resp.result !== undefined) {
                entry.resolve(resp.result);
            } else {
                entry.resolve(resp);
            }
        }
        handleRequestCompleted(payload) {
            const responseId = (() => {
                try {
                    const r = payload?.response;
                    return (typeof r === "string" ? JSON.parse(r) : r)?.id;
                } catch (e) {
                    return undefined;
                }
            })();
            const requestId = (payload && payload.requestId) || responseId || 0;

            try {
                const entry = this.pendingRequests.get(requestId);

                if (!entry) {
                    console.warn("[Ethereum Wrapper] No pending request found for ID:", requestId);
                    return;
                }

                this._processResponse(payload && payload.response, entry.method, entry);
            } catch (e) {
                console.error('[Ethereum Wrapper] requestCompletedEvent handler error', e);
            } finally {
                if (requestId) {
                    this.pendingRequests.delete(requestId);
                }
            }
        }

        on(event, handler) {
            if (typeof handler !== 'function') return this;
            const set = this.listeners.get(event) || new Set();
            set.add(handler);
            this.listeners.set(event, set);
            return this;
        }

        once(event, handler) {
            if (typeof handler !== 'function') return this;
            const self = this;
            function onceHandler() {
                try { 
                    handler.apply(null, arguments); 
                } finally {
                    self.removeListener(event, onceHandler);
                }
            }
            return this.on(event, onceHandler);
        }

        removeListener(event, handler) {
            const set = this.listeners.get(event);
            if (!set) return this;
            set.delete(handler);
            if (set.size === 0) this.listeners.delete(event);
            return this;
        }

        removeAllListeners(event) {
            if (event) {
                this.listeners.delete(event);
            } else {
                this.listeners.clear();
            }
            return this;
        }

        // Deprecated aliases for compatibility
        addListener(event, handler) { 
            return this.on(event, handler); 
        }
        
        off(event, handler) { 
            return this.removeListener(event, handler); 
        }
    }

    let provider = null;

    function install() {
        if (provider) {
            return;
        }
        provider = new EthereumProvider();

        if (!window.ethereum) {
            try {
                // A page that puts its own provider here changes nothing and gets no exception
                Object.defineProperty(window, 'ethereum', {
                    get: () => provider,
                    set: () => {},
                    configurable: true,
                    enumerable: true
                });
            } catch (e) {
                window.ethereum = provider; // the page has a variable of this name
            }
            window.dispatchEvent(new Event('ethereum#initialized'));
        } else {
            console.warn('[Ethereum Wrapper] window.ethereum already present; skipping install');
        }
    }

    function attach(nativeEthereum) {
        install();
        provider.attach(nativeEthereum);
    }
    
    // Return public API if needed
    const instance = {
        EthereumProvider: EthereumProvider,
        get provider() { return provider; },
        attach: attach
    };
    
    // Store instance globally to prevent duplicate loading
    window.__ETHEREUM_WRAPPER_INSTANCE__ = instance;

    // Before any script of the page: a dApp may take window.ethereum for a provider of its own.
    // The web channel may never answer a frame, so there the provider comes with attach().
    if (window === window.top) {
        install();
    }
    
    return instance;

})(); // IIFE end
