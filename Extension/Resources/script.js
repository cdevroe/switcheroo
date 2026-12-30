const send = message => browser.runtime.sendNativeMessage("Switcheroo", message);
const web = value => /^https?:\/\//i.test(value);

async function pick(tab, url, move = false) {
    if (!web(url)) return;
    const response = await send({op: "pick", url, move});
    if (move && response?.id) {
        pending.set(response.id, {tab: tab.id, url});
        setTimeout(() => pending.delete(response.id), 300000);
    }
}

const pending = new Map();
browser.action.onClicked.addListener(tab => pick(tab, tab.url));
browser.runtime.onInstalled.addListener(() => {
    browser.contextMenus.create({id: "link", title: "Open Link in Another Profile…", contexts: ["link"]});
    browser.contextMenus.create({id: "move", title: "Move Tab to Another Profile…", contexts: ["page"]});
});
browser.contextMenus.onClicked.addListener((info, tab) => {
    if (info.menuItemId === "link") return pick(tab, info.linkUrl);
    if (info.menuItemId === "move") return pick(tab, tab.url, true);
});

async function handle(message) {
    const {op, id} = message.userInfo ?? message;
    if (!id) return;
    if (op === "finish") {
        const source = pending.get(id);
        pending.delete(id);
        if (!source || !(await send({op: "status", id}))?.close) return;
        const current = await browser.tabs.get(source.tab);
        if (current.url === source.url && !current.pinned) await browser.tabs.remove(source.tab);
        return;
    }
    if (op === "pair") {
        const tabs = await browser.tabs.query({active: true});
        if (tabs.some(t => !t.incognito && t.url === "about:blank#switcheroo-" + id))
            await send({op, id});
        return;
    }
    if (op !== "route") return;
    const windows = await browser.windows.getAll({windowTypes: ["normal"]});
    const candidates = windows.filter(w => !w.incognito);
    const target = candidates.find(w => w.focused) || candidates[0];
    if (!target) return;
    const request = await send({op: "claim", id});
    if (!request?.url) return;
    await browser.tabs.create({windowId: target.id, url: request.url, active: true});
    await send({op: "opened", id});
    await browser.windows.update(target.id, {focused: true});
}

function connect() {
    const port = browser.runtime.connectNative("Switcheroo");
    port.onMessage.addListener(message => handle(message).catch(() => {}));
    port.onDisconnect.addListener(() => setTimeout(connect, 3000));
}
connect();
