// koennensiebittelauterreden WebAssembly Beamer-Vorschau & OBS-Lower-Third
(async function () {
  const STATE_CAP = 65536;
  const OUT_CAP = 16384;
  const enc = new TextEncoder();
  const dec = new TextDecoder();
  const $ = (id) => document.getElementById(id);

  if (new URLSearchParams(window.location.search).get("beamer") === "1") {
    document.body.classList.add("beamer-only");
  }

  const resp = await fetch("koennensiebittelauterreden.wasm");
  const mod = await WebAssembly.instantiate(await resp.arrayBuffer(), {});
  const wasm = mod.instance.exports;
  if (wasm.__wasm_call_ctors) wasm.__wasm_call_ctors();

  const statePtr = wasm.blood_alloc(STATE_CAP, 16) >>> 0;
  const outPtr = wasm.blood_alloc(OUT_CAP, 16) >>> 0;

  function memU8() {
    return new Uint8Array(wasm.memory.buffer);
  }
  function allocBytes(bytes) {
    const ptr = wasm.blood_alloc(Math.max(1, bytes.length), 1) >>> 0;
    memU8().set(bytes, ptr);
    return [ptr, bytes.length];
  }
  function freeBytes(ptr, len) {
    wasm.blood_free(ptr, Math.max(1, len), 1);
  }

  wasm.sub_init(statePtr, STATE_CAP);
  let snap = null;

  function refresh() {
    const n = wasm.sub_render_json(statePtr, STATE_CAP, outPtr, OUT_CAP) >>> 0;
    if (!n) return;
    snap = JSON.parse(dec.decode(memU8().slice(outPtr, outPtr + n)));

    const badge = $("statusBadge");
    badge.textContent = snap.stateSymbol + " " + snap.state;
    badge.classList.toggle("live", snap.stateId === 0);

    $("btnPredigtToggle").textContent = snap.stateId === 0
      ? "Predigt: LIVE beenden -> PAUSE"
      : "Predigt: LIVE einschalten";

    const bar = $("overlayBar");
    const txt = $("overlayText");
    bar.classList.toggle("hidden", !snap.visible || snap.lines.length === 0);
    bar.classList.toggle("top", snap.positionId === 1);
    bar.classList.toggle("bottom", snap.positionId === 0);
    bar.style.background = snap.bg;
    bar.style.color = snap.fg;
    bar.style.borderColor = snap.border;
    // Vorschau-Schriftgroesse proportional skaliert
    txt.style.fontSize = Math.round(snap.fontPt * 0.45) + "px";
    txt.textContent = snap.lines.join("\n");

    $("promptOut").textContent = "Whisper-Prompt: " + snap.whisperPrompt;
    $("metaOut").textContent =
      "Chunks: " + snap.chunkCount +
      " | Wörterbuch: " + snap.glossaryCount +
      " | Skript-Begriffe: " + snap.scriptHintCount +
      " | Ausblenden in: " + Math.ceil(snap.silenceRemainingMs / 1000) + "s";
  }

  function applyLayout() {
    wasm.sub_set_layout(
      statePtr,
      STATE_CAP,
      Number($("inWidth").value) >>> 0,
      Number($("selLines").value) >>> 0,
      Number($("selSilence").value) >>> 0,
      Number($("selFont").value) >>> 0,
      Number($("selPos").value) >>> 0,
      Number($("selTheme").value) >>> 0
    );
    refresh();
  }

  function pushChunk(text) {
    const [p, l] = allocBytes(enc.encode(text));
    wasm.sub_push_chunk(statePtr, STATE_CAP, p, l, BigInt(Date.now()));
    freeBytes(p, l);
    refresh();
  }

  function loadScriptText(text) {
    const [p, l] = allocBytes(enc.encode(text));
    wasm.sub_load_script(statePtr, STATE_CAP, p, l);
    freeBytes(p, l);
    refresh();
  }

  $("btnPredigtToggle").onclick = () => {
    const nextState = (snap && snap.stateId === 0) ? 1 : 0;
    wasm.sub_set_state(statePtr, STATE_CAP, nextState, BigInt(Date.now()));
    refresh();
  };
  $("btnStumm").onclick = () => {
    wasm.sub_set_state(statePtr, STATE_CAP, 2, BigInt(Date.now()));
    refresh();
  };
  $("btnClear").onclick = () => {
    wasm.sub_clear(statePtr, STATE_CAP, BigInt(Date.now()));
    refresh();
  };

  for (const id of ["inWidth", "selLines", "selFont", "selPos", "selTheme", "selSilence"]) {
    $(id).onchange = applyLayout;
  }

  $("btnSendChunk").onclick = () => {
    const v = $("inChunk").value.trim();
    if (!v) return;
    pushChunk(v);
    $("inChunk").value = "";
  };
  $("btnSendManual").onclick = () => {
    const v = $("inChunk").value.trim();
    if (!v) return;
    const [p, l] = allocBytes(enc.encode(v));
    wasm.sub_push_manual(statePtr, STATE_CAP, p, l, BigInt(Date.now()));
    freeBytes(p, l);
    $("inChunk").value = "";
    refresh();
  };

  $("btnApplyScript").onclick = () => loadScriptText($("txtScript").value);
  $("fileScript").onchange = async (e) => {
    const f = e.target.files && e.target.files[0];
    if (!f) return;
    const text = await f.text();
    $("txtScript").value = text;
    loadScriptText(text);
  };

  $("btnAddGlossary").onclick = () => {
    const line = $("inGlossary").value.trim();
    if (!line) return;
    const [p, l] = allocBytes(enc.encode(line));
    wasm.sub_load_glossary_line(statePtr, STATE_CAP, p, l);
    freeBytes(p, l);
    $("inGlossary").value = "";
    refresh();
  };

  $("btnSimSermon").onclick = () => {
    const sampleScript = "Predigt über Epheser 6,10 in der Gregoriuskirche in Neckarwestheim. Dietrich Bonhoeffer und Agrypnuntes.";
    $("txtScript").value = sampleScript;
    loadScriptText(sampleScript);
    wasm.sub_set_state(statePtr, STATE_CAP, 0, BigInt(Date.now()));
    refresh();

    const chunks = [
      "♪ (Gesang) (Orgel) [Musik]",
      "[Musik] Liebe Gemeinde in neckar westheim, wir lesen heute efeser 6,10.",
      "Untertitel der Amara.org-Community",
      "Dietrich Bonnhoefer sprach in der Gregoriuskirch über Agrypnountes und das abendmal."
    ];
    chunks.forEach((c, idx) => setTimeout(() => pushChunk(c), idx * 1400));
  };

  setInterval(() => {
    wasm.sub_tick_ms(statePtr, STATE_CAP, BigInt(Date.now()));
    refresh();
  }, 500);

  refresh();
})();
