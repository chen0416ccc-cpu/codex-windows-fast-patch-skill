'use strict';

// The tab and the saved-chat list can load the same module in either order.
// Keep the webpack loader outside the callback (its title shadows the loader).
function createSideMenu(load, createThreadMenu, request, svg) {
  const menu = createThreadMenu(load('PsLZ'), request);
  const icon = load('ISAq').Y(svg);
  const message = load('Wm8S').z({ id: 'cwfp.thread.provider', defaultMessage: '会话提供商' });
  return function insert(scope, { hostId, threadId }, items) {
    if (hostId !== load('kfGJ').f || !threadId) return items;
    const ctx = { threadId, getRpc: () => scope.get(load('l00C').u, hostId)?.rpc,
      notify: text => scope.get(load('SGsN').I).danger(text) };
    const inline = menu.submenu(ctx, undefined);
    function add(submenu) {
      const entry = { id: 'cwfp-provider', beforePin: true, icon, message, submenu };
      return [items[0], entry, ...items.slice(1)];
    }
    if (!window.showNativeContextMenu) return add(inline);
    // Windows can use a native list and an in-app tab menu in the same
    // window. Native serialization reads the snapshot, while React invokes
    // renderWithPresentation and refreshes the rows on submenu open.
    return menu.native(ctx.getRpc, threadId).then(snapshot => add(menu.submenu(ctx, snapshot)
      .map((row, i) => ({ ...row, renderWithPresentation: i ? () => null : inline[0].renderWithPresentation }))));
  };
}

module.exports = { createSideMenu };
