"""Optional offline smoke test of the embedded controls. Requires Python Playwright and Chrome."""
import sys, tempfile
from pathlib import Path
from playwright.sync_api import sync_playwright
if len(sys.argv) != 2:
    raise SystemExit('Usage: python test-provider-routing-ui.py <scratch directory>')
root=Path(tempfile.mkdtemp(prefix='routing-ui-', dir=sys.argv[1]))
scripts=Path(__file__).resolve().parent
ui=(scripts/'provider-routing-ui.cjs').read_text('utf8')
css='button,input{appearance:none;border:0;padding:0;margin:0} input[type=checkbox]{display:none} body{margin:0}'
with sync_playwright() as pw:
    b=pw.chromium.launch(channel='chrome',headless=True)
    page=b.new_page(viewport={'width':944,'height':818},device_scale_factor=1.25)
    page.set_default_timeout(2800)
    page.on('pageerror',lambda e: print('error', e))
    page.on("console", lambda msg: print(msg.text[:120]) if msg.type=='error' else None)
    page.context.set_offline(True)
    page.set_content('<!DOCTYPE html><html lang="zh-CN" data-theme="dark"><head></head><body><main><h2>模型提供商与网关</h2><div id="list"></div><div id="mount"></div></main></body></html>')
    page.add_style_tag(content=css)
    page.add_style_tag(content='''
    :root,html[data-theme="dark"]{color-scheme:dark;background:#101112;color:#f4f4f5;--bd:#ffffff1a;--mute:#a9a9ad}
    html[data-theme="light"]{color-scheme:light;background:#fff;color:#1e1e1e;--bd:#0000001a;--mute:#606064}
    body{font:14px "Segoe UI","Microsoft YaHei",sans-serif;color:inherit;background:inherit}
    main{max-width:768px;margin:0 auto;padding:26px 12px;color:inherit}
    h2{font-size:22px;font-weight:600;margin-bottom:22px}
    .provider{display:flex;align-items:center;gap:13px;border-top:1px solid var(--bd);height:68px}
    .provider small{font-size:13px;color:var(--mute);display:block}
    .provider i{display:block;width:13px;height:6px;border:1.5px solid;border-radius:2px;margin:4px;box-shadow:0 3px 0 -2.1px currentColor}
    #list{margin-bottom:34px}
    ''')
    page.add_script_tag(content='let module={exports:{}};\n'+ui+'''
    const providers = [
      {id:"custom",name:"openai",host:"api.north.example"},
      {id:"openai",name:"OpenAI",host:""},
      {id:"hub",name:"openai",host:"hub.example"},
      {id:"work",name:"工作专用",host:"work.example"},
      {id:"deepseek",name:"deepseek",host:"api.deepseek.example"},
      {id:"home",name:"个人网关",host:"home.example"},
      {id:"backup",name:"openai",host:"hub.example"}];
    const d={providers, defaultId:'custom',follow:false,current:'work',effectiveId:'work',managed:false,route:null,exceptionCount:0};
    const view=createRoutingView(async (_,cmd)=>{
      if(cmd.op==='default')d.defaultId=cmd.provider;
      if(cmd.op==='policy')d.follow=cmd.follow;
      if(cmd.op==='route'){d.route={mode:cmd.mode,provider:cmd.provider,original:'work'}; d.exceptionCount=cmd.mode==='inherit'?0:1}
      if(cmd.op==='restoreAll'){d.follow=false;d.route=null;d.exceptionCount=0}
      d.effectiveId=d.route?.mode==='fixed'?d.route.provider:d.route?.mode==='original'||!d.follow?'work':d.defaultId;
      return {...d};
    });
    document.querySelector('#list').innerHTML=providers.slice(0,3).map(p=>'<div class="provider"><i></i><div><b>'+p.name+'</b><small>'+(p.host||'内置提供商')+'</small></div></div>').join('');
    const show=()=>view.openProviderDialog({},'sample');
    const unmount=view.mount(document.querySelector('#mount'),{rpc:{}});
    ''')
    def shot(name,clip=None):
        page.wait_for_timeout(200)
        page.screenshot(path=str(root/(name+'.png')),clip=clip)
    def click(cls):page.locator(cls).first.click()
    panel=page.locator('#mount')
    clip={'x':70,'y':194,'width':810,'height':320}
    shot('independent',clip)
    page.locator('.row .label').first.click()
    assert page.locator('.popup').is_visible()
    shot('quick')
    page.locator('.popup .option').nth(2).click()
    assert 'hub.example' in page.locator('.picker').inner_text()
    page.locator('.row .label').last.click()
    assert page.locator('.toggle').get_attribute('aria-checked')=='true'
    page.mouse.move(4,4)
    shot('unified',clip)
    page.locator('.row .help').last.click()
    page.mouse.move(6,6)
    assert page.get_by_role('tooltip').is_visible()
    page.keyboard.press('Escape')
    assert page.get_by_role('tooltip').count()==0
    page.locator('.row .help').last.hover()
    shot('tip')
    page.keyboard.press('Escape')
    page.mouse.move(5,5)
    page.evaluate('() => {show()}')
    assert page.locator('.dialog .selected .sub').inner_text()=='hub.example · hub'
    shot('thread')
    page.locator('.dialog .query').fill('home')
    page.keyboard.press('Enter')
    assert page.locator('dialog').count()==0
    page.evaluate('() => {show()}')
    shot('pinned')
    page.keyboard.press('Escape')
    page.evaluate("document.documentElement.setAttribute('data-theme','light');window.dispatchEvent(new Event('focus'))")
    shot('day',clip)
    click('.reset')
    shot('reset')
    click('.neutral')
    click('.reset')
    click('.primary')
    assert page.locator('.toggle').get_attribute('aria-checked')=='false'
    page.set_viewport_size({'width':355,'height':600})
    shot('narrow')
    page.evaluate('() => {show()}')
    shot('thinThread')
    assert page.locator('.dialog .selected .name').inner_text()=='工作专用'
    page.locator('.dialog .option').last.click()
    assert page.evaluate('d.route.provider')=='backup'
    page.evaluate('() => {show()}')
    assert page.locator('.dialog .selected .sub').inner_text()=='hub.example · backup'
    page.locator('.dialog .defaults .option').first.click()
    assert page.evaluate('d.effectiveId')=='work'
    page.evaluate("d.managed=true; window.dispatchEvent(new Event('focus'))")
    assert page.locator('.toggle').is_disabled() and page.locator('.picker').is_disabled()
    assert page.evaluate('document.documentElement.scrollWidth<=innerWidth')

    # The settings panel can sit against the bottom edge of a short webview.
    # Exercise the real quick-switch popover there so a long provider list is
    # positioned above the anchor and remains reachable inside the viewport.
    page.set_viewport_size({'width': 768, 'height': 500})
    page.evaluate('''() => {
        d.managed = false;
        const mount = document.querySelector('#mount');
        mount.style.position = 'fixed';
        mount.style.left = '12px';
        mount.style.right = '12px';
        mount.style.bottom = '0';
        mount.style.width = '640px';
        mount.style.maxWidth = 'calc(100vw - 24px)';
    }''')
    page.evaluate("window.dispatchEvent(new Event('focus'))")
    page.wait_for_timeout(80)
    page.locator('.row .label').first.click()
    page.wait_for_timeout(120)
    popup = page.locator('.popup')
    assert popup.is_visible()
    shot('bottomQuick')
    bounds = popup.bounding_box()
    assert bounds and bounds['y'] >= 0 and bounds['y'] + bounds['height'] <= 500, bounds
    titles = popup.locator('.option').evaluate_all('(items) => items.map(item => item.title)')
    assert any('hub.example' in title and 'hub' in title for title in titles)
    assert any('hub.example' in title and 'backup' in title for title in titles)
    popup.locator('.option').last.scroll_into_view_if_needed()
    assert popup.locator('.option').last.is_visible()
    page.keyboard.press('Escape')
    print('PASS settings, labels, search, help, independent and unified routing, per-chat choices, restoration and managed mode',root)
    b.close()
