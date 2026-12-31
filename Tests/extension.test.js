const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

function simulate({authorized = true, pinned = false, changed = false, incognito = false} = {}) {
    const calls = [];
    const url = "https://example.com/";
    let select, action;
    const messages = [];
    const browser = {
        action: {onClicked: {addListener(listener) {action = listener;}}},
        contextMenus: {onClicked: {addListener(listener) {select = listener;}}},
        runtime: {
            onInstalled: {addListener() {}},
            connectNative() {
                return {onMessage: {addListener() {}}, onDisconnect: {addListener() {}}};
            },
            async sendNativeMessage(_, msg) {
                messages.push({...msg});
                calls.push(msg.op);
                if (msg.op === "pick") return {id: "move-id"};
                if (msg.op === "status") return {close: authorized};
                return authorized ? {url} : {};
            }
        },
        windows: {
            async getAll() {return [{id: 12, incognito: true, focused: true}, {id: 32, incognito}];},
            async update(id) {calls.push("focus-" + id);}
        },
        tabs: {
            async query() {return [{incognito, url: "about:blank#switcheroo-pair-id"}];},
            async get() {return {url: changed ? "https://example.org" : url, pinned};},
            async remove(id) {calls.push("remove-" + id);},
            async create({windowId}) {calls.push("open-" + windowId);}
        }
    };
    const context = {browser, setTimeout() {}};
    vm.runInNewContext(fs.readFileSync("Extension/Resources/script.js", "utf8"), context);
    return {calls, messages, action, handle: context.handle, move: () => select({menuItemId: "move"}, {id: 25, url})};
}

test("the toolbar hands off the current page without requesting a move", async () => {
    const sim = simulate();
    for (const url of [undefined, "about:blank", "file:///private/test"]) {
        await sim.action({id: 25, url});
    }
    assert.deepEqual(sim.messages, []);
    const url = "https://example.com/";
    await sim.action({id: 25, url});
    assert.deepEqual(sim.messages, [{op: "pick", url, move: false}]);
    await sim.handle({op: "finish", id: "move-id"});
    assert.deepEqual(sim.calls, ["pick"]);
});

test("only the paired extension opens one tab and acknowledges it", async () => {
    const target = simulate();
    await target.handle({op: "route", id: "request-id"});
    assert.deepEqual(target.calls, ["claim", "open-32", "opened", "focus-32"]);
    const other = simulate({authorized: false});
    await other.handle({userInfo: {op: "route", id: "request-id"}});
    assert.deepEqual(other.calls, ["claim"]);
});

test("private windows are excluded from pairing and routing", async () => {
    for (const incognito of [true, false]) {
        const sim = simulate({incognito});
        await sim.handle({op: "pair", id: "wrong-id"});
        assert.deepEqual(sim.calls, []);
        await sim.handle({op: "pair", id: "pair-id"});
        assert.deepEqual(sim.calls, incognito ? [] : ["pair"]);
        if (incognito) {
            await sim.handle({op: "route", id: "request-id"});
            assert.deepEqual(sim.calls, []);
        }
    }
});

test("move closes only an unchanged, unpinned tab after acknowledgement", async () => {
    for (const options of [{pinned: true}, {changed: true}, {authorized: false}, {}]) {
        const sim = simulate(options);
        await sim.move();
        assert.deepEqual(sim.calls, ["pick"]);
        await sim.handle({op: "finish", id: "move-id"});
        assert.equal(sim.calls.includes("remove-25"), !Object.keys(options).length);
    }
});
