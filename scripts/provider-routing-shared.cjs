'use strict';

const { createProviderRouter } = require('./provider-routing-runtime.cjs');
const { createContextLimits } = require('./provider-routing-limits.cjs');
const { routingRequest, createRoutingView } = require('./provider-routing-ui.cjs');
const { verifySelection, refreshProviders } = require('./provider-routing-menu.cjs');
const { createContextUI } = require('./provider-routing-context-ui.cjs');
const { createThreadMenu } = require('./provider-routing-thread-menu.cjs');
const { createProviderFooter } = require('./provider-routing-menu.cjs');

const literal = fn => '(' + fn.toString().replace(/\r\n/g, '\n') + ')';
const code = fn => [createThreadMenu, createProviderFooter, createRoutingView].includes(fn) ?
  '((createContextUI)=>' + literal(fn) + ')(' + literal(createContextUI) + ')' : literal(fn);
const view = code(createRoutingView) + '(' + code(routingRequest) + ')';
const swapIcon = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"><path d="M3 6.5h14m-3.5-3.5L17 6.5 13.5 10M17 13.5H3M6.5 10 3 13.5 6.5 17"/></svg>';
const settingsPrefix = 'const cwfpSettings=' + view + ',cwfpVerify=' + code(verifySelection) +
  ',cwfpRefresh=' + code(refreshProviders) + ',cwfpRequest=' + code(routingRequest) + ';' +
  'function CwfpControls(props){return cwfpSettings.policyPanel(props,c)}' +
  'function CwfpPolicy(props){const [revision,change]=c.useState(0);c.useEffect(()=>{' +
  'const update=()=>change(n=>n+1);window.addEventListener("cwfp-provider-state-change",update);' +
  'return()=>window.removeEventListener("cwfp-provider-state-change",update)},[]);' +
  'return (0,a.jsx)(CwfpControls,props,revision)}';

function bridgeEdits(queue, responseId) {
  const bridge = 'this.clientRequestQueue=new ' + queue + '({prepareDesktopRequest:this.options.prepareDesktopRequest,prepareRequest:e=>';
  const internal = 'let n=this.options.prepareDesktopRequest?.(e,!1);';
  const response = 'deliverResponse(e,t){var r,n;let i=Date.now(),s=' + responseId + '(e.id);';
  return [
    [bridge, 'this.cwfpRouting=' + code(createProviderRouter) + '(this,' + code(createContextLimits) + ');' +
      'this.clientRequestQueue=new ' + queue + '({prepareDesktopRequest:(e,t)=>{const native=this.options.prepareDesktopRequest?.(e,t);' +
      'if(!this.cwfpRouting.interested(e))return native;const alive=this.captureRequestLifetime();' +
      'return Promise.resolve(native??e).then(req=>(alive(),this.cwfpRouting.prepare(req))).then(req=>(alive(),req))},prepareRequest:e=>'],
    [internal, internal + 'if(!t?.cwfpRoutingInternal&&this.cwfpRouting.interested(e)){const alive=this.captureRequestLifetime();' +
      'return Promise.resolve(n??e).then(req=>(alive(),this.cwfpRouting.prepare(req))).then(req=>(alive(),this.dispatchInternalRequest(req,t)))}'],
    [response, response + 'e=this.cwfpRouting.decorate(e);']
  ];
}

function markedEdits({ version, edits }) {
  return edits.map(([old, value], index) =>
    [old, '/*cwfp-routing-' + version + '-' + index + '*/' + value + '/*cwfp-end-' + index + '*/']);
}

module.exports = { code, swapIcon, settingsPrefix, bridgeEdits, markedEdits };
