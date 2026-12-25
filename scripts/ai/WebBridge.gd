extends Node
## 網頁版專用的 HTML 輸入層：
## - 文字輸入列（中文輸入法、手機鍵盤都由瀏覽器處理，比畫布內輸入穩定）
## - 選照片／拍照（真的 <input type=file>，由玩家直接點，手機瀏覽器才會允許）
## 桌機／編輯器執行時 is_web() 為 false，UI 會改用 Godot 自己的 LineEdit 與 FileDialog。

signal text_submitted(text: String)
signal photo_picked(full_b64: String, thumb_b64: String)
signal photo_failed(reason: String)
signal photo_cancelled

var _text_cb
var _photo_cb
var _photo_err_cb
var _photo_cancel_cb

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not is_web():
		return
	_text_cb = JavaScriptBridge.create_callback(func(args): text_submitted.emit(str(args[0])))
	_photo_cb = JavaScriptBridge.create_callback(func(args): photo_picked.emit(str(args[0]), str(args[1])))
	_photo_err_cb = JavaScriptBridge.create_callback(func(args): photo_failed.emit(str(args[0])))
	_photo_cancel_cb = JavaScriptBridge.create_callback(func(_args): photo_cancelled.emit())
	var window = JavaScriptBridge.get_interface("window")
	window.yonganTextSubmit = _text_cb
	window.yonganPhotoPicked = _photo_cb
	window.yonganPhotoFailed = _photo_err_cb
	window.yonganPhotoCancel = _photo_cancel_cb
	JavaScriptBridge.eval(_install_js(), true)

func is_web() -> bool:
	return OS.has_feature("web")

func show_text_bar(placeholder: String, max_length: int = 120, send_label: String = "送出") -> void:
	if is_web():
		JavaScriptBridge.eval("window.YonganUI && window.YonganUI.showText(%s, %d, %s)" % [JSON.stringify(placeholder), max_length, JSON.stringify(send_label)], true)

func hide_text_bar() -> void:
	if is_web():
		JavaScriptBridge.eval("window.YonganUI && window.YonganUI.hideText()", true)

func set_text_busy(busy: bool) -> void:
	if is_web():
		JavaScriptBridge.eval("window.YonganUI && window.YonganUI.busy(%s)" % ("true" if busy else "false"), true)

## HTML 輸入列占畫面高度的比例（還沒顯示時用預估值）
func text_bar_fraction() -> float:
	if not is_web():
		return 0.0
	var v = JavaScriptBridge.eval("(function(){var b=document.getElementById('yongan-text');var h=(b&&b.offsetHeight)||68;return h/Math.max(1,window.innerHeight);})()", true)
	return clampf(float(v), 0.0, 0.5) if (v is float or v is int) else 0.1

func show_photo_picker(title: String, help: String) -> void:
	if is_web():
		JavaScriptBridge.eval("window.YonganUI && window.YonganUI.showPhoto(%s, %s)" % [JSON.stringify(title), JSON.stringify(help)], true)

func hide_photo_picker() -> void:
	if is_web():
		JavaScriptBridge.eval("window.YonganUI && window.YonganUI.hidePhoto()", true)

func download_png(bytes: PackedByteArray, filename: String) -> void:
	if is_web():
		JavaScriptBridge.download_buffer(bytes, filename, "image/png")

func _install_js() -> String:
	return """
(function(){
 if (window.YonganUI) return;
 const css = `
 #yongan-text{display:none;position:fixed;left:0;right:0;bottom:0;z-index:9990;padding:10px max(12px,env(safe-area-inset-right)) calc(10px + env(safe-area-inset-bottom)) max(12px,env(safe-area-inset-left));background:rgba(26,58,52,.96);border-top:3px solid #d6ad60;box-sizing:border-box;font-family:system-ui,-apple-system,"Noto Sans TC",sans-serif}
 #yongan-text form{display:flex;gap:8px;max-width:760px;margin:0 auto}
 #yongan-text input{flex:1;min-width:0;min-height:46px;padding:0 14px;border:2px solid #d8c69d;border-radius:12px;background:#fff6dc;color:#264c46;font-size:17px;outline:none}
 #yongan-text input:focus{border-color:#f4d989;box-shadow:0 0 0 3px rgba(244,217,137,.35)}
 #yongan-text button{min-width:76px;min-height:46px;border:2px solid #f4d989;border-radius:12px;background:#397f73;color:#fff;font:700 16px system-ui,-apple-system,sans-serif}
 #yongan-text button:disabled{opacity:.55}
 #yongan-photo{display:none;position:fixed;inset:0;z-index:9995;place-items:center;padding:18px;background:rgba(12,25,22,.86);font-family:system-ui,-apple-system,"Noto Sans TC",sans-serif;color:#f8f1db}
 #yongan-photo .card{box-sizing:border-box;width:min(calc(100vw - 36px),440px);padding:20px;border:3px solid #d8ad58;border-radius:18px;background:#214e45;box-shadow:0 16px 50px rgba(0,0,0,.38);text-align:center}
 #yongan-photo .t{font-size:22px;font-weight:750;margin-bottom:10px}
 #yongan-photo .h{font-size:15px;line-height:1.6;margin-bottom:14px;color:#f3e6c4}
 #yongan-photo label,#yongan-photo button{display:block;box-sizing:border-box;width:100%;min-height:50px;margin-top:10px;padding:13px;border:2px solid #f4d989;border-radius:12px;font:700 17px system-ui,-apple-system,sans-serif;cursor:pointer}
 #yongan-photo label{background:#d6ad60;color:#1d3d37}
 #yongan-photo button{background:#173c35;color:#fff}
 #yongan-photo .m{min-height:22px;margin-top:10px;color:#ffe39a;font-size:15px}
 `;
 const style=document.createElement('style'); style.textContent=css; document.head.appendChild(style);
 const bar=document.createElement('div'); bar.id='yongan-text';
 bar.innerHTML='<form autocomplete="off"><input id="yongan-text-input" type="text" enterkeyhint="send"><button id="yongan-text-send" type="submit">送出</button></form>';
 document.body.appendChild(bar);
 const input=bar.querySelector('input'), send=bar.querySelector('button');
 let composing=false, compEnd=0;
 input.addEventListener('compositionstart', ()=>{ composing=true; });
 input.addEventListener('compositionend', ()=>{ composing=false; compEnd=Date.now(); });
 bar.querySelector('form').addEventListener('submit', e=>{ e.preventDefault(); if(composing||Date.now()-compEnd<150) return; const v=input.value.trim(); if(!v||send.disabled) return; input.value=''; window.yonganTextSubmit(v); });
 ['keydown','keyup','keypress'].forEach(k=>bar.addEventListener(k, e=>e.stopPropagation()));
 const ph=document.createElement('div'); ph.id='yongan-photo';
 ph.innerHTML='<div class="card"><div class="t"></div><div class="h"></div><label>拍照或選一張照片<input type="file" accept="image/*" hidden></label><div class="m" role="status"></div><button type="button">先不要</button></div>';
 document.body.appendChild(ph);
 const file=ph.querySelector('input'), msg=ph.querySelector('.m');
 ph.querySelector('button').onclick=()=>{ ph.style.display='none'; window.yonganPhotoCancel(); };
 function shrink(img, max, q){ const s=Math.min(1, max/Math.max(img.naturalWidth,img.naturalHeight)); const c=document.createElement('canvas'); c.width=Math.max(1,Math.round(img.naturalWidth*s)); c.height=Math.max(1,Math.round(img.naturalHeight*s)); const g=c.getContext('2d'); g.fillStyle='#fff'; g.fillRect(0,0,c.width,c.height); g.drawImage(img,0,0,c.width,c.height); return c.toDataURL('image/jpeg', q).split(',')[1]; }
 file.addEventListener('change', ()=>{
  const f=file.files && file.files[0]; file.value=''; if(!f) return;
  if(f.size>25*1024*1024){ msg.textContent='這張照片太大了，換一張試試看'; return; }
  msg.textContent='照片整理中…';
  const url=URL.createObjectURL(f); const img=new Image();
  img.onload=()=>{ try{ const full=shrink(img,1024,0.82), thumb=shrink(img,192,0.75); URL.revokeObjectURL(url); msg.textContent=''; ph.style.display='none'; window.yonganPhotoPicked(full, thumb); } catch(e){ msg.textContent='這張照片讀不出來，換一張試試看'; window.yonganPhotoFailed('decode'); } };
  img.onerror=()=>{ URL.revokeObjectURL(url); msg.textContent='這種照片格式讀不出來，請換 JPG 或 PNG'; window.yonganPhotoFailed('format'); };
  img.src=url;
 });
 window.YonganUI={
  showText:(p,max,label)=>{ input.placeholder=p; input.maxLength=max; send.textContent=label; send.disabled=false; input.disabled=false; input.readOnly=false; input.value=''; bar.style.display='block'; setTimeout(()=>{ input.value=''; input.focus({preventScroll:true}); },350); },
  hideText:()=>{ bar.style.display='none'; input.blur(); },
  busy:(b)=>{ send.disabled=b; input.readOnly=b; },
  showPhoto:(t,h)=>{ ph.querySelector('.t').textContent=t; ph.querySelector('.h').textContent=h; msg.textContent=''; ph.style.display='grid'; },
  hidePhoto:()=>{ ph.style.display='none'; }
 };
})();
"""
