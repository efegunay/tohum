import sys, subprocess, os, html
S=sys.argv[1]; only=sys.argv[2] if len(sys.argv)>2 else None
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
slides=[
 ("1-bugun","#F3EFE6","#1F3A2B",
  ("Küçük adımlar, her gün.","Alışkanlıklarını tek dokunuşla işaretle. Hesap yok, reklam yok."),
  ("Small steps, every day.","Check off your habits with one tap. No account, no ads.")),
 ("3-istatistik","#E6EEE3","#1F3A2B",
  ("Serin büyüdükçe gör.","Haftalık özet, seriler ve son beş haftan bir bakışta."),
  ("Watch your streaks grow.","Weekly summary, streaks and your last five weeks at a glance.")),
 ("2-gunluk","#EFE9F1","#2E2440",
  ("Gününü birkaç cümleyle yaz.","Günün sorusu, ruh hali, fotoğraf ve ses notu."),
  ("Write your day in a few lines.","A daily question, your mood, photos and voice notes.")),
 ("5-ruh-hali","#F5EDE3","#3B2A1A",
  ("Ruh halini ay ay izle.","Hangi günler iyi geçti, takvimde hemen gör."),
  ("Your mood, month by month.","See your good days at a glance on the calendar.")),
 ("4-su","#E4EEF3","#173244",
  ("Su ve kafein, tek dokunuş.","İstersen Sağlık'a da yazılır. Veriler telefonunda kalır."),
  ("Water and caffeine, one tap.","Optionally saved to Health. Your data stays on your phone.")),
]
devices={
 # Cihaz her görselde aynı yerde durur: alt kenardan `bottom` kadar yukarıda, başlık uzunluğundan bağımsız.
 "iphone":dict(W=1320,H=2868,top=170,head=104,sub=46,dw=960,radius=114,bezel=22,bottom=120,ratio=2868/1320),
 "ipad":dict(W=2064,H=2752,top=170,head=120,sub=52,dw=1480,radius=70,bezel=26,bottom=130,ratio=2752/2064),
}
out=os.path.join(S,"market","out"); os.makedirs(out,exist_ok=True)  # S: ekran görüntülerinin bulunduğu klasör
for dev,d in devices.items():
  for lang in ("tr","en"):
    for i,(name,bg,fg,tr,en) in enumerate(slides):
      key=f"{dev}-{lang}-{name}"
      if only and only not in key: continue
      head,sub=(tr if lang=="tr" else en)
      img=f"file://{S}/shots/{dev}/{lang}/{name}.png"
      W,H=d["W"],d["H"]
      devH=round(d["dw"]*d["ratio"])+2*d["bezel"]
      devTop=H-d["bottom"]-devH
      devLeft=(W-d["dw"]-2*d["bezel"])//2
      page=f'''<!doctype html><html><head><meta charset="utf-8"><style>
*{{margin:0;padding:0;box-sizing:border-box}}
html,body{{width:{W}px;height:{H}px;overflow:hidden;background:{bg};}}
body{{position:relative;display:flex;flex-direction:column;align-items:center;padding-top:{d["top"]}px;
 font-family:-apple-system,"SF Pro Display",sans-serif;color:{fg};}}
h1{{font-family:"New York","Iowan Old Style",Georgia,serif;font-weight:600;font-size:{d["head"]}px;
 line-height:1.08;letter-spacing:-0.01em;text-align:center;text-wrap:balance;max-width:{W-200}px;}}
p{{margin-top:{int(d["head"]*0.38)}px;font-size:{d["sub"]}px;line-height:1.35;font-weight:400;opacity:.72;
 text-align:center;text-wrap:balance;max-width:{int(W*0.74)}px;}}
.dev{{position:absolute;top:{devTop}px;left:{devLeft}px;width:{d["dw"]+2*d["bezel"]}px;padding:{d["bezel"]}px;background:#111;border-radius:{d["radius"]+d["bezel"]}px;
 box-shadow:0 2px 0 rgba(255,255,255,.08) inset,0 40px 80px -30px rgba(0,0,0,.35),0 12px 24px -12px rgba(0,0,0,.25);}}
.dev img{{display:block;width:100%;border-radius:{d["radius"]}px;}}
</style></head><body>
<h1>{html.escape(head)}</h1><p>{html.escape(sub)}</p>
<div class="dev"><img src="{img}"></div>
</body></html>'''
      hp=os.path.join(S,"market",key+".html"); open(hp,"w").write(page)
      png=os.path.join(out,f"{dev}-{lang}-{i+1}.png")
      subprocess.run([CHROME,"--headless=new","--disable-gpu","--hide-scrollbars","--allow-file-access-from-files",
        f"--window-size={W},{H}","--force-device-scale-factor=1",f"--screenshot={png}","file://"+hp],
        stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=60)
      print(png)
