import puppeteer from 'puppeteer-core';
import { spawn } from 'child_process';
import { writeFileSync } from 'fs';
const [,, mode, ...rest] = process.argv; // stills t1 t2 ... | video out.mp4 dur
const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  headless: 'new', args: ['--allow-file-access-from-files', '--force-color-profile=srgb'] });
const page = await browser.newPage();
await page.setViewport({ width: 1920, height: 1080, deviceScaleFactor: 1 });
await page.goto('file://' + process.cwd() + '/index_en.html');
await page.evaluate(() => window.ready);
const shot = async t => { await page.evaluate(t => window.frame(t), t); return page.screenshot({ type: 'jpeg', quality: 95 }); };
if (mode === 'stills') {
  for (const t of rest) writeFileSync(`stills_en/${t}.jpg`, await shot(+t));
} else {
  const [out, dur] = rest, n = Math.round(+dur * 30);
  const ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-framerate', '30', '-c:v', 'mjpeg', '-i', '-',
    '-c:v', 'libx264', '-preset', 'slow', '-crf', '16', '-pix_fmt', 'yuv420p', out], { stdio: ['pipe', 'inherit', 'inherit'] });
  for (let i = 0; i < n; i++) { const b = await shot(i / 30); if (!ff.stdin.write(b)) await new Promise(r => ff.stdin.once('drain', r)); }
  ff.stdin.end(); await new Promise(r => ff.on('close', r));
}
await browser.close();
