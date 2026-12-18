// Embedded inside the replay closure. Only the displayed comparison and
// recorded lap samples support replies. No hidden quiz state is consulted.
(() => {
  const body = $('reviewBody'), challenge = $('challenge');
  if (!body?.insertBefore || challenge?.parentElement !== body) return;
  const seconds = ms => (Math.abs(ms) / 1000).toFixed(3) + ' s';
  const difference = ms => Math.abs(ms) < 5 ? 'within 0.005 s' : seconds(ms) + (ms < 0 ? ' faster' : ' slower');
  const normal = s => String(s).normalize('NFKD').toLowerCase().replace(/ł/g,'l').replace(/ß/g,'ss').replace(/\p{M}/gu,'').replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
  const numbers = 'zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty'.split(' ');
  const solo = independenceProgress(R.laps);
  let summary, previous;
  function marker(p, pair) {
    // Match the first observed 15% brake crossing before the apex. A trace
    // starting under pressure cannot tell us where the driver began.
    const a = passAt(p.row, POS, pair.start);
    if (a[BRK] >= .15) return null;
    let last = a;
    for (const f of p.row) {
      if (f[POS] <= pair.start) continue;
      if (f[POS] > pair.c.pos) break;
      if (f[BRK] >= .15) {
        const pos = last[POS] + (f[POS] - last[POS]) * (.15 - last[BRK]) / (f[BRK] - last[BRK]);
        return (pair.c.pos - pos) * R.lengthM;
      }
      last = f;
    }
    return null;
  }

  function answer(question) {
    const q = normal(question);
    const match = q.match(/\b(?:turn|corner|t) *(?:number )?(\d+|[a-z]+)\b/);
    const n = !match ? -1 : /^\d+$/.test(match[1]) ? Number(match[1]) : numbers.indexOf(match[1]);
    const names = R.corners.map((c,k) => ({ k, name:normal(c.nickname || c.name) }))
      .filter(x => x.name && (' ' + q + ' ').includes(' ' + x.name + ' ')).sort((a,b) => b.name.length-a.name.length);
    const k = n >= 0 ? n - 1 : names[0]?.k;
    const say = (title, text, pair = null) => ({ title, text, pair });
    if(n < 0 && names.length > 1 && names[0].name === names[1].name) {
      const turns = names.filter(x=>x.name===names[0].name).map(x=>'T'+(x.k+1)).join(', ');
      return say('Which turn?', 'This section includes '+turns+'. Ask with one T number.');
    }
    if (k !== undefined && !R.corners[k]) return say('No such turn', 'This layout has ' + R.corners.length + ' turns. Try a turn from the replay.');
    const focus = previous || highlightPair;
    if (k === undefined && /\b(solo|quiet|independent|unaided|alone|improving|consistent|consistency|without help)\b/.test(q)) {
      if (!solo?.pace) return say('Solo check', 'I have ' + (solo?.soloCount || 0) + ' clean Solo laps here. Three give a median, six give a trend.');
      const trend = !solo.previous ? 'Six clean laps unlock a trend.' : solo.previous.change === 'steady' ?
        'Pace held steady against the previous three.' : 'That is ' + difference(solo.previous.ms) + ' than the previous median.';
      return say('Solo pace', 'Last three clean laps, median ' + lapTime(solo.pace) + ', spread ' + seconds(solo.spread) +
        '. ' + trend + ' ' + solo.cleanAttempts + ' of the last ' + solo.attempts + ' eligible attempts were clean.');
    }
    if (k === undefined && /\b(fastest|best lap|personal best|pb)\b/.test(q)) {
      const clean = R.laps.filter(l => l.valid && l.quality === 'clean' && Number.isFinite(l.ms) && l.ms > 0 &&
        ['guided','adaptive','light','route','solo'].includes(l.help)).sort((a,b) => a.ms - b.ms);
      const best = clean[0];
      if (!best) return say('No clear comparison', 'I need a clean timed lap with a recorded assistance mode.');
      const peer = clean.find(l => l !== best && l.help === best.help);
      return say('Quickest clean lap', 'Lap ' + best.n + ' in ' + best.help + ' mode took ' + lapTime(best.ms) + '. ' +
        (!peer ? 'There is no second clean lap in that mode.' : 'The gap to the next quickest in that mode was ' +
          seconds(peer.ms-best.ms) + ' on lap ' + peer.n + '. A lap time alone can’t explain why.'));
    }
    summary ||= sessionDebrief(R);
    const eligible = summary.pairs.filter(p => p.label !== 'Recorded' && p.before.lap.quality === 'clean' && p.after.lap.quality === 'clean');
    const lost = /\b(loss|lost|losing|lose|cost|worst)\b/.test(q);
    let p = k === undefined ? focus : focus?.k === k ? focus : null;
    if (k !== undefined && !p) p = eligible.find(row => row.k === k && !row.history);
    if (k === undefined && lost) {
      const ranked = eligible.filter(x => !x.history).sort((a,b) => b.ms-a.ms);
      if (ranked.length && ranked[0].ms < 50) return say('No clear setback', 'No measured turn in this ' + summary.label +
        ' comparison lost 0.05 s or more. Check the spread in your Solo laps.');
      p = ranked[0];
    }
    if (!p || p.label === 'Recorded') return say('Missing comparison', (k === undefined ? 'This view' : R.corners[k].name) +
      ' needs two clean passes with recorded help and complete traces in the same mode. Try “fastest lap” or “Solo pace”.');
    const a = p.before, b = p.after, c = p.c;
    const title = c.name + '   /   ' + (p.history ? 'Earlier ' : '') + p.label + '   /   L' + a.lap.n + ' → L' + b.lap.n;
    const at = (pass, pos, field) => passAt(pass.row, POS, pos)[field];
    if (/\b(brak\w*|marker|pedal|stop\w*)\b/.test(q)) {
      const x = marker(a,p), y = marker(b,p);
      const why = x === null || y === null ? 'I can’t see both brake onsets. One trace may start under braking or never cross the threshold.' :
        'Brake input crossed 15% about ' + Math.round(x) + ' m and ' + Math.round(y) + ' m before the apex. ' +
          (Math.abs(x-y) < 3 ? 'The markers were within 3 m.' : 'The second crossing was roughly ' + Math.round(Math.abs(x-y)) + ' m ' + (x>y?'later.':'earlier.'));
      return say(title, why + ' Check the approach speeds before drawing a conclusion.', p);
    }
    if (/\b(exit|speed|throttle|power|gas|entry|apex)\b/.test(q)) {
      const speeds = pass => [p.entry,c.pos,p.exit].map(pos => Math.round(at(pass,pos,V))).join(' / ');
      const throttle = pass => Math.round(at(pass,p.exit,GAS)*100) + '%';
      return say(title, 'Entry, apex, exit in km/h. Earlier ' + speeds(a) + '. Later ' + speeds(b) +
        '. Throttle at exit went from ' + throttle(a) + ' to ' + throttle(b) + '.', p);
    }
    if (/\b(practice|practise|drill|next|try|fix|improve|exercise)\b/.test(q)) {
      return say(title, debriefCopy(summary,p,lapTime).drill + ' Then repeat without prompts.', p);
    }
    if (k === undefined && !lost && !/\b(why|what changed|compare|delta|gap|slower|faster|there|that|again)\b/.test(q))
      return say('Ask about this session', 'Try “What changed?”, “Braking at T2”, “Exit speed”, “Solo pace” or “Next drill”.');
    const apex = (at(b,c.pos,LT)-b.t0) - (at(a,c.pos,LT)-a.t0);
    return say(title, (lost && k === undefined ? 'Largest measured setback. ' : '') +
      'At the apex the later pass was ' + difference(apex) + ' and it finished the section ' + difference(p.ms) +
      '. ' + (p.repeated ? 'All three later passes moved in this direction against the first median.' :
        'This pair alone can’t establish a trend.') + ' Compare the pedal traces to test why.', p);
  }

  const create = (tag, text, cls) => {
    const element = document.createElement(tag);
    if (text) element.textContent = text;
    if (cls) element.className = cls;
    return element;
  };
  const button = (text, action) => {
    const b = create('button', text);
    b.type = 'button'; b.addEventListener('click',action); return b;
  };
  const chat = create('details', '', 'panel');
  chat.id = 'pitChat';
  const css = create('style', `
  #pitChat {margin:0 0 14px; padding:0 18px; background:var(--panel)}
  #pitChat summary {padding:15px 3px; cursor:pointer; font:660 16px var(--body); color:var(--ink); letter-spacing:-.02em}
  #pitChat summary::marker {color:var(--yellow)}
  #pitChat summary small {font:600 11px var(--mono); color:var(--muted); letter-spacing:.04em; float:right; line-height:20px}
  #pitChat form,#pitChat .quick {display:flex; gap:7px; flex-wrap:wrap; margin-bottom:12px}
  #pitChat input {flex:1 1 200px; min-width:0; color:var(--ink); background:var(--well); border:1px solid var(--line); padding:10px 12px; font:16px var(--body); border-radius:6px}
  #pitChat button {min-height:40px; font-size:13px; padding:0 11px}
  #pitChat .send {background:var(--yellow);color:var(--bg)}
  #pitChat .prompt {border-left:3px solid var(--gas);padding:3px 14px; margin:4px 0 14px; max-width:76ch; overflow-wrap:anywhere}
  #pitChat .prompt p {margin-top:5px; font-size:15px; color:var(--ink)}
  #pitChat .prompt .label {color:var(--gas)}
  #pitChat .asked {color:var(--muted); font-size:13px; margin:0 0 9px}
  #pitChat .notice {color:var(--yellow); margin-bottom:12px}
  #pitChat .notice:empty {display:none}
  @media(max-width:480px){#pitChat {padding-inline:12px} #pitChat summary small {font-size:10px} #pitChat input {flex-basis:100%}}
  `);
  const heading = create('summary','Ask your engineer');
  heading.append(create('small','ON DEVICE'));
  const box = create('div','','prompt'), asked = create('div','','asked'), title = create('div','','label'), reply = create('p');
  box.setAttribute('role','status'); box.hidden=true;
  box.append(asked,title,reply);
  const form=create('form'), input=create('input'), send=create('button','Ask','send');
  input.placeholder='Ask about a turn, your laps or the next drill';
  input.setAttribute('aria-label','Question for the replay engineer');
  input.maxLength=180; input.autocomplete='off'; input.spellcheck=false; send.type='submit';
  const buttons = create('div','','quick'), notice=create('p','','notice');
  notice.setAttribute('role','status');
  const open = () => chat.open && !body.hidden && !$('exercise')?.open && !document.hidden;
  let reader, listener, speechChecked=false, speech, micReady=false, audio, localVoice;
  function stop() {
    const rec=listener;
    listener=null;
    try { rec?.abort(); } catch {}
    if (reader) { reader=null; try { audio.cancel(); } catch {} }
    mic.textContent='Ask by voice'; read.textContent='Read aloud'; notice.textContent='';
  }
  function ask(value) {
    if (!open()) return;
    const text=String(value).trim().slice(0,180);
    if (!text) return;
    stop();
    const response=answer(text);
    previous=response.pair;
    asked.textContent=text; title.textContent=response.title; reply.textContent=response.text;
    box.hidden=false; input.value='';
    read.hidden=!localVoice;
    jump.hidden=!previous || $('duel').hidden;
  }
  const jump=button('Show both passes',()=>{
    if (!open() || !previous) return;
    stop();
    $('segment').value=previous.history ? 'history' : String(previous.k);
    $('segment').dispatchEvent(new Event('change'));
    $('apexSlice').click();
    $('debrief').scrollIntoView({block:'start'});
  });
  const read=button('Read aloud',()=>{
    if (reader) return stop();
    if (!open() || !localVoice || box.hidden) return;
    stop(); setPlaying(false); pauseComparison();
    try {
      const voice=audio.getVoices().find(v=>v.localService===true && v.voiceURI===localVoice.voiceURI && /^en(?:-|$)/i.test(v.lang));
      if (!voice) return;
      const spoken=reply.textContent.replace(/\b(\d+):(\d\d\.\d{3})\b/g, (_,m,s)=>
        (Number(m) ? Number(m)+' minutes ' : '') + Number(s)+' seconds')
        .replace(/(\d) s\b/g,(_,n)=>n+' seconds').replace(/(\d) m\b/g,(_,n)=>n+' metres');
      const item=new window.SpeechSynthesisUtterance(spoken);
      item.voice=voice; item.lang=voice.lang;
      if (item.voice?.localService!==true) return;
      item.onend=item.onerror=()=>{ if (reader===item) { reader=null; read.textContent='Read aloud'; } };
      reader=item; read.textContent='Stop reading'; audio.speak(item);
    } catch { stop(); notice.textContent='Use the written reply here.'; }
  });
  const mic=button('Ask by voice',()=>{
    if (listener) return stop();
    if (!micReady || !open()) return;
    stop(); setPlaying(false); pauseComparison();
    try {
      const rec=new speech();
      rec.lang='en-US'; rec.continuous=false; rec.interimResults=false; rec.processLocally=true;
      if (rec.processLocally!==true) return;
      rec.onresult=e=>{
        if (listener!==rec || !open()) return;
        const transcript=e.results?.[0]?.[0]?.transcript;
        if (transcript) ask(transcript);
      };
      rec.onerror=()=>{ if(listener===rec) { stop(); notice.textContent='Voice input is unavailable. Type the question instead.'; } };
      rec.onend=()=>{ if(listener===rec) stop(); };
      listener=rec; mic.textContent='Stop listening'; notice.textContent='Listening on this device…'; rec.start();
    } catch { stop(); notice.textContent='Voice input is unavailable. Type the question instead.'; }
  });
  mic.hidden=read.hidden=jump.hidden=true;
  function voices() {
    try {
      localVoice=audio?.getVoices().find(v=>v.localService===true && /^en(?:-|$)/i.test(v.lang));
      read.hidden=!localVoice || box.hidden;
    } catch { read.hidden=true; }
  }
  async function prepareSpeech() {
    if (speechChecked) return;
    speechChecked=true;
    try {
      if (window.SpeechSynthesisUtterance && window.speechSynthesis) {
        audio=window.speechSynthesis;
        voices(); audio.addEventListener?.('voiceschanged',voices);
      }
    } catch {}
    try {
      if (!window.isSecureContext || window.top!==window) return;
      speech=window.SpeechRecognition || window.webkitSpeechRecognition;
      if (!speech?.available || !('processLocally' in speech.prototype)) return;
      micReady=await speech.available({langs:['en-US'],processLocally:true})==='available';
      mic.hidden=!micReady;
    } catch { mic.hidden=true; }
  }
  for (const prompt of ['What changed?', 'Where did I lose?', 'Brake marker', 'Exit speed', 'Solo pace', 'Next drill'])
    buttons.append(button(prompt,()=>ask(prompt)));
  buttons.append(jump,read);
  form.append(input,send,mic);
  form.addEventListener('submit',e=>{ e.preventDefault(); ask(input.value); });
  chat.addEventListener('toggle',()=>{ if(open()) prepareSpeech(); else stop(); });
  chat.addEventListener('keydown',e=>e.stopPropagation());
  $('segment').addEventListener('change',()=>{ previous=null; box.hidden=read.hidden=jump.hidden=true; stop(); });
  $('begin').addEventListener('click',stop);
  document.addEventListener('visibilitychange',()=>{ if(document.hidden) stop(); });
  window.addEventListener('pagehide',stop);
  chat.append(heading,css,box,form,buttons,notice);
  body.insertBefore(chat,challenge);
})();
