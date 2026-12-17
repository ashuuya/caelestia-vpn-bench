// SPDX-License-Identifier: GPL-3.0-or-later
//
// JSON-lines client for caelestia-vpn-bench-2d. Starts the daemon on demand.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string daemonCommand: Quickshell.env("CAELESTIA_VPN_BENCH_DAEMON") || `${Quickshell.env("HOME")}/.local/bin/caelestia-vpn-bench-2d`
    readonly property string socketPath: `${Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/" + Quickshell.env("UID")}/caelestia-vpn-bench-2/daemon.sock`

    property bool connected: false
    property string lastError: ""
    property var _callbacks: ({})
    property var _queue: []
    property int _nextId: 1
    property bool _starting: false

    signal event(string name, var data)

    function request(method, params, callback) {
        const id = root._nextId++;
        const line = JSON.stringify({ id: id, method: method, params: params || {} });
        if (callback)
            root._callbacks[id] = callback;
        if (root.connected) {
            socket.write(line + "\n");
            socket.flush();
        } else {
            root._queue.push(line);
        }
        return id;
    }

    function _flush() {
        for (const line of root._queue) {
            socket.write(line + "\n");
            socket.flush();
        }
        root._queue = [];
    }

    function _handle(line) {
        let message;
        try {
            message = JSON.parse(line);
        } catch (e) {
            console.warn("daemon: bad line", line);
            return;
        }
        if (message.event !== undefined) {
            root.event(String(message.event), message.data === undefined ? ({}) : message.data);
            return;
        }
        const id = message.id;
        if (id === undefined)
            return;
        const callback = root._callbacks[id];
        delete root._callbacks[id];
        if (message.ok === false) {
            root.lastError = String(message.error || "error");
            if (callback)
                callback(null, root.lastError);
        } else if (callback) {
            callback(message.result === undefined ? ({}) : message.result, "");
        }
    }

    function _startDaemon() {
        if (root._starting)
            return;
        root._starting = true;
        Quickshell.execDetached([root.daemonCommand]);
    }

    Socket {
        id: socket

        path: root.socketPath

        parser: SplitParser {
            splitMarker: "\n"
            onRead: data => root._handle(data)
        }

        onConnectionStateChanged: {
            root.connected = socket.connected;
            if (socket.connected) {
                root._starting = false;
                root.lastError = "";
                root._flush();
            } else {
                root._queue = [];
            }
            root.connectedChanged();
        }

        onError: error => {
            root.lastError = String(error);
            if (!root._starting)
                root._startDaemon();
        }
    }

    Timer {
        interval: 1200
        running: !root.connected
        repeat: true
        onTriggered: {
            socket.connected = true;
            if (!root._starting)
                root._startDaemon();
        }
    }

    Component.onCompleted: socket.connected = true
}
