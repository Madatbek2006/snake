import { readFileSync, writeFileSync } from 'fs';
const SR = 48000, DUR = 21.5, N = Math.round(SR * DUR);
const L = new Float32Array(N), R = new Float32Array(N);   // сухая смесь
const VL = new Float32Array(N), VR = new Float32Array(N); // посыл в общий зал
const BEAT = 0.5;
const mtof = m => 440 * Math.pow(2, (m - 69) / 12);
function add(t0, buf, gain = 1, pan = 0, verb = 0.2) {
  const s = Math.round(t0 * SR), gl = gain * Math.cos((pan + 1) * Math.PI / 4), gr = gain * Math.sin((pan + 1) * Math.PI / 4);
  for (let i = 0; i < buf.length; i++) { const j = s + i; if (j < 0 || j >= N) continue;
    L[j] += buf[i] * gl; R[j] += buf[i] * gr; VL[j] += buf[i] * gl * verb; VR[j] += buf[i] * gr * verb; }
}
function lp(buf, fc) { const a = 1 - Math.exp(-2 * Math.PI * fc / SR); let y = 0; for (let i = 0; i < buf.length; i++) { y += a * (buf[i] - y); buf[i] = y; } return buf; }
const env = (i, n, a, r) => Math.min(1, i / (a * SR)) * Math.min(1, (n - i) / (r * SR));
// --- инструменты ---
function square(m, d, duty = 0.25) { const n = Math.round(d * SR), f = mtof(m), b = new Float32Array(n);
  for (let i = 0; i < n; i++) { const ph = (i * f / SR) % 1; b[i] = (ph < duty ? 1 : -1) * env(i, n, 0.003, 0.02) * Math.exp(-i / SR * 2.5); } return lp(lp(lp(b, 3200), 3200), 5000); }
function marimba(m, d = 0.6) { const n = Math.round(d * SR), f = mtof(m), b = new Float32Array(n);
  for (let i = 0; i < n; i++) { const t = i / SR; b[i] = (Math.sin(2 * Math.PI * f * t) * Math.exp(-t * 7) + 0.35 * Math.sin(2 * Math.PI * f * 4 * t) * Math.exp(-t * 26) + 0.12 * Math.sin(2 * Math.PI * f * 10 * t) * Math.exp(-t * 60)) * Math.min(1, t / 0.002); } return b; }
function pluck(m, d = 0.9) { const n = Math.round(d * SR), f = mtof(m), b = new Float32Array(n);
  for (let i = 0; i < n; i++) { const t = i / SR; let s = 0; for (let h = 1; h <= 6; h++) s += Math.sin(2 * Math.PI * f * h * t) / h * Math.exp(-t * (3 + h * 2.2));
    b[i] = s * Math.min(1, t / 0.004) * Math.min(1, (n - i) / (0.05 * SR)); } return b; }
function pad(m, d) { const n = Math.round(d * SR), f = mtof(m), b = new Float32Array(n);
  for (let i = 0; i < n; i++) { const t = i / SR; let s = 0; for (const dt of [-0.12, 0, 0.11]) { const ph = (t * f * Math.pow(2, dt / 12)) % 1; s += 2 * ph - 1; }
    b[i] = s / 3 * env(i, n, 0.35, 0.9); } return lp(lp(b, 1400), 1400); }
function bass(m, d) { const n = Math.round(d * SR), f = mtof(m), b = new Float32Array(n);
  for (let i = 0; i < n; i++) { const t = i / SR; b[i] = (Math.sin(2 * Math.PI * f * t) + 0.3 * Math.sin(4 * Math.PI * f * t)) * env(i, n, 0.005, 0.06) * (0.7 + 0.3 * Math.exp(-t * 6)); } return lp(b, 900); }
function kick() { const n = Math.round(0.35 * SR), b = new Float32Array(n); let ph = 0;
  for (let i = 0; i < n; i++) { const t = i / SR, f = 48 + 90 * Math.exp(-t * 32); ph += f / SR; b[i] = Math.sin(2 * Math.PI * ph) * Math.exp(-t * 9) * Math.min(1, t / 0.001); } return b; }
let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647 * 2 - 1;
function noise(d, fc, decay, hp = 0) { const n = Math.round(d * SR), b = new Float32Array(n); let y = 0, z = 0; const a = 1 - Math.exp(-2 * Math.PI * fc / SR);
  for (let i = 0; i < n; i++) { y += a * (rnd() - y); let v = y; if (hp) { z += 0.35 * (v - z); v = v - z; } b[i] = v * Math.exp(-i / SR * decay) * Math.min(1, i / (0.002 * SR)); } return b; }
const clap = () => lp(noise(0.25, 2600, 24, 1), 3000), hat = () => lp(noise(0.05, 8000, 80, 1), 7000);
function blip(m0, m1, d) { const n = Math.round(d * SR), b = new Float32Array(n); let ph = 0;
  for (let i = 0; i < n; i++) { const k = i / n, f = mtof(m0 + (m1 - m0) * k); ph += f / SR; b[i] = ((ph % 1) < 0.5 ? 1 : -1) * (1 - k); } return lp(b, 4000); }
function sweep(d) { const n = Math.round(d * SR), b = new Float32Array(n); let y = 0;
  for (let i = 0; i < n; i++) { const k = i / n, a = 1 - Math.exp(-2 * Math.PI * (300 + 6000 * k * k) / SR); y += a * (rnd() - y); b[i] = y * k * k; } return b; }
function boom() { const n = Math.round(1.6 * SR), b = new Float32Array(n); let ph = 0;
  for (let i = 0; i < n; i++) { const t = i / SR, f = 40 + 60 * Math.exp(-t * 10); ph += f / SR; b[i] = Math.sin(2 * Math.PI * ph) * Math.exp(-t * 3.2); } return b; }
// --- гармония: до мажор, такт = 2 с; C G Am F ---
const CH = [[60, 64, 67], [55, 59, 62, 67], [57, 60, 64], [53, 57, 60]];
const ROOT = [36, 43, 45, 41];
// мотив: восьмые по аккорду
const MOTIF = [[4, 7, 12, 7, 4, 7, 12, 14], [2, 7, 11, 7, 2, 7, 11, 12], [4, 9, 12, 9, 4, 9, 12, 16], [5, 9, 12, 9, 7, 9, 12, 14]];
const BASEN = [60, 60, 60, 60]; // мотив строится от ноты «до»
const mel = (bar, k) => 72 + [[4,7,12,7,4,7,12,14],[2,7,11,7,2,7,11,14],[0,4,9,4,0,4,9,12],[0,5,9,5,7,5,9,11]][bar % 4][k];
// Сцена 1 (0–3): одинокая 8-битная мелодия, как на старом телефоне
for (let k = 0; k < 12; k++) { const t = k * 0.25, bar = Math.floor(t / 2); add(t, square(mel(bar, k % 8), 0.22), 0.16, 0.0, 0.25); }
add(1.8, blip(84, 96, 0.09), 0.12, 0, 0.2);             // пиксельная змейка съела пиксель
add(2.0, lp(sweep(1.0), 5000), 0.3, 0, 0.35);                    // разгон в 3D
for (let k = 0; k < 4; k++) add(2.5 + k * 0.125, noise(0.08, 6000, 40, 1), 0.08 + k * 0.03, k % 2 ? 0.2 : -0.2, 0.3);
// Сцены 2–5 (3–17): вся группа
add(3.0, boom(), 0.55, 0, 0.3); add(3.0, noise(1.4, 7000, 3.5, 1), 0.10, 0, 0.6);
for (let bar = 0; bar < 7; bar++) {
  const t0 = 3.0 + bar * 2, c = bar % 4;
  for (let b = 0; b < 4; b++) {
    const t = t0 + b * BEAT;
    add(t, kick(), 0.55, 0, 0.05);
    if (b % 2) add(t, clap(), 0.16, 0.05, 0.35);
    add(t + 0.25, hat(), 0.035, 0.35, 0.1);
    add(t, bass(ROOT[c], 0.24), 0.32, 0, 0.02); add(t + 0.25, bass(ROOT[c] + 12, 0.2), 0.16, 0, 0.02);
  }
  for (const [i, m] of CH[c].entries()) { add(t0, pad(m, 2.1), 0.07, i % 2 ? 0.4 : -0.4, 0.5); }
  for (const s of [0.5, 1.25, 1.5]) for (const m of CH[c]) add(t0 + s, pluck(m + 12, 0.5), 0.045, -0.3, 0.35);
  for (let k = 0; k < 8; k++) add(t0 + k * 0.25, marimba(mel(c, k), 0.5), 0.13, 0.25, 0.3);
}
// Сцена 6 (17–21.5): логотип и финальный аккорд
add(17.0, boom(), 0.4, 0, 0.3); add(17.15, blip(72, 91, 0.12), 0.06, 0, 0.4);
for (const [i, m] of [60, 64, 67, 72].entries()) { add(17.0, pad(m, 4.4), 0.05, i % 2 ? 0.4 : -0.4, 0.6); add(17.0, pluck(m + 12, 2.5), 0.07, 0, 0.5); }
add(17.0, bass(36, 4.2), 0.3, 0, 0.05);
for (const [t, m] of [[17.7, 76], [18.25, 79], [18.8, 84]]) add(t, marimba(m, 1.2), 0.16, 0.2, 0.45);
for (const [i, m] of [72, 76, 79, 84].entries()) add(19.6 + i * 0.12, marimba(m, 1.5), 0.08, -0.2 + i * 0.13, 0.6);
// Хруст яблока из игры — тихо, в том же зале
const raw = readFileSync('eat.wav'); const d0 = raw.indexOf('data') + 8, n44 = (raw.length - d0) >> 1;
const eat = new Float32Array(Math.round(n44 * SR / 44100));
for (let i = 0; i < eat.length; i++) { const x = i * 44100 / SR, j = Math.floor(x); eat[i] = (raw.readInt16LE(d0 + 2 * Math.min(j, n44 - 1)) / 32768); }
lp(eat, 7000);
for (const t of [4.517, 5.633, 8.783, 9.15, 12.517, 13.633, 14.633, 15.35, 16.633]) add(t, eat, 0.22, 0.1, 0.25);
// --- общий зал (Шрёдер) ---
function reverb(x) { const y = new Float32Array(N); const combs = [1557, 1617, 1491, 1422].map(d => ({ d: Math.round(d * SR / 44100), b: new Float32Array(Math.round(d * SR / 44100)), i: 0, f: 0 }));
  for (let n = 0; n < N; n++) { let s = 0; for (const c of combs) { const o = c.b[c.i]; c.f = o * 0.7 + c.f * 0.3; c.b[c.i] = x[n] + c.f * 0.82; c.i = (c.i + 1) % c.d; s += o; } y[n] = s / 4; }
  for (const d of [225, 556, 441]) { const b = new Float32Array(d); let i = 0; for (let n = 0; n < N; n++) { const o = b[i]; const v = y[n] + o * 0.5; b[i] = v; y[n] = o - v * 0.5; i = (i + 1) % d; } }
  return lp(y, 6000); }
const wl = reverb(VL), wr = reverb(VR);
let peak = 0; for (let i = 0; i < N; i++) { L[i] += wl[i] * 0.6; R[i] += wr[i] * 0.6; peak = Math.max(peak, Math.abs(L[i]), Math.abs(R[i])); }
// мягкий ограничитель + затухание в конце
const out = Buffer.alloc(44 + N * 4);
out.write('RIFF', 0); out.writeUInt32LE(36 + N * 4, 4); out.write('WAVEfmt ', 8); out.writeUInt32LE(16, 16); out.writeUInt16LE(1, 20); out.writeUInt16LE(2, 22);
out.writeUInt32LE(SR, 24); out.writeUInt32LE(SR * 4, 28); out.writeUInt16LE(4, 32); out.writeUInt16LE(16, 34); out.write('data', 36); out.writeUInt32LE(N * 4, 40);
const g = 0.9 / peak;
for (let i = 0; i < N; i++) { const fade = Math.min(1, (N - i) / (0.6 * SR)); for (const [ch, a] of [[0, L], [1, R]]) { const v = Math.tanh(a[i] * g * 1.2) / Math.tanh(1.2) * fade; out.writeInt16LE(Math.round(Math.max(-1, Math.min(1, v)) * 32000), 44 + i * 4 + ch * 2); } }
writeFileSync('music.wav', out); console.log('peak', peak.toFixed(2));
