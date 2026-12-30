// Synthesizes the sound effects of CastRing's specials into CastRing/Media as
// MP3s. WAV copies to listen to, and a picture of the waveforms, go in
// tests/out. All of it is built from noise and sine waves, nothing sampled.
//
//   npm install            (once, in tools/)
//   node make_cast_sounds.js

const fs = require("fs");
const path = require("path");
const { Mp3Encoder } = require("lamejs");

const RATE = 44100;
// The encoder and the decoder add about this much silence at the front, so
// anything that must meet the animation is placed this much early.
const LAG = 0.025;

const media = path.join(__dirname, "..", "CastRing", "Media");
const previews = path.join(__dirname, "..", "tests", "out");

// Building blocks -------------------------------------------------------------

let seed = 1;
function random() { // repeatable, so a rebuild gives the same files
    seed = (seed * 16807) % 2147483647;
    return seed / 2147483647;
}
const noise = () => random() * 2 - 1;

const value = (v, t) => (typeof v === "function" ? v(t) : v);

// A two-pole filter. freq may change over time.
function filter(kind, freq, q) {
    let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
    return (x, t) => {
        const w = 2 * Math.PI * Math.min(value(freq, t), RATE * 0.45) / RATE;
        const alpha = Math.sin(w) / (2 * q), cos = Math.cos(w);
        let b0, b1, b2;
        if (kind === "low") { b1 = 1 - cos; b0 = b2 = b1 / 2; }
        else if (kind === "high") { b1 = -(1 + cos); b0 = b2 = -b1 / 2; }
        else { b0 = alpha; b1 = 0; b2 = -alpha; }
        const y = (b0 * x + b1 * x1 + b2 * x2 + 2 * cos * y1 - (1 - alpha) * y2) / (1 + alpha);
        x2 = x1; x1 = x; y2 = y1; y1 = y;
        return y;
    };
}

// Rises over `attack` seconds, then dies away with time constant `decay`.
const hit = (attack, decay) => (t) => (t < attack ? t / attack : Math.exp(-(t - attack) / decay));

// Adds a layer: make(t) is called for each sample from `at` for `length`.
function add(out, at, length, gain, make) {
    const from = Math.round(at * RATE), count = Math.round(length * RATE);
    for (let i = 0; i < count && from + i < out.length; i++) {
        if (from + i < 0) continue;
        const t = i / RATE;
        const edge = Math.min(1, (length - t) / 0.01); // no click at the end
        out[from + i] += gain * edge * make(t);
    }
}

// A sine (or other shape) whose pitch may change.
function tone(freq, shape = Math.sin) {
    let phase = 0;
    return (t) => {
        phase += 2 * Math.PI * value(freq, t) / RATE;
        return shape(phase);
    };
}
const saw = (p) => ((p / Math.PI) % 2) - 1;

// Filtered noise with an envelope.
function hiss(out, at, length, gain, kind, freq, q, env) {
    const f = filter(kind, freq, q);
    add(out, at, length, gain, (t) => f(noise(), t) * env(t));
}

// Struck metal or a bell: partials that are not whole multiples, the high
// ones dying first.
function ring(out, at, base, ratios, decay, gain) {
    ratios.forEach((ratio, i) => {
        const osc = tone(base * ratio), env = hit(0.001, decay / (1 + i * 0.6));
        const beat = tone(base * ratio * 1.006);
        add(out, at, decay * 4, gain / (1 + i * 1.3), (t) => (osc(t) + 0.5 * beat(t)) * env(t));
    });
}
const METAL = [1, 2.32, 3.93, 5.51, 7.9];
const BELL = [1, 2, 2.76, 4.07, 5.4];

// Sparse electric snaps. rate is snaps per second and may change.
function crackle(out, at, length, gain, rate, env) {
    const f = filter("band", 1700, 0.8);
    let left = 0, level = 0;
    add(out, at, length, gain, (t) => {
        if (random() < value(rate, t) / RATE) {
            left = 20 + Math.floor(random() * 90);
            level = 0.4 + 0.6 * random();
        }
        let x = 0;
        if (left > 0) { left--; x = noise() * level * 3; }
        return f(x, t) * env(t);
    });
}

// A plucked string: a burst of noise going round a delay line, losing its top
// end each time round (Karplus and Strong).
function pluck(out, at, note, length, gain) {
    const period = Math.round(RATE / (440 * 2 ** ((note - 69) / 12)));
    const line = Array.from({ length: period }, noise);
    for (let k = 0; k < 2; k++) { // a soft finger, not a pick
        for (let i = 0; i < period; i++) line[i] = (line[i] + line[(i + 1) % period]) / 2;
    }
    let at_ = 0;
    add(out, at, length, gain, (t) => {
        const y = line[at_], next = (at_ + 1) % period;
        line[at_] = 0.997 * (y + line[next]) / 2;
        at_ = next;
        return y * Math.min(1, t / 0.004) * Math.exp(-t / (length * 0.45));
    });
}

// The sounds ------------------------------------------------------------------

const MEET = 0.13 - LAG; // Hammer and Anvil's orbs collide (HIT * LASTS)

const SOUNDS = {
    // A short rising whoosh, a ringing clang, a low thud.
    stormstrike_anvil: [1.0, (out) => {
        hiss(out, 0, MEET + 0.02, 1.1, "band", (t) => 140 + 1500 * (t / MEET) ** 2, 1.4,
            (t) => Math.min(1, (t / MEET) ** 2));
        ring(out, MEET, 290, METAL, 0.18, 0.17);
        hiss(out, MEET, 0.08, 0.9, "high", 900, 0.7, hit(0.001, 0.015));
        add(out, MEET, 0.55, 0.8, ((osc, env) => (t) => osc(t) * env(t))(
            tone((t) => 36 + 60 * Math.exp(-t / 0.08)), hit(0.004, 0.17)));
    }, 0.72],
    // Two crackles closing in, a sharp clap, a rolling rumble.
    stormstrike_thunder: [1.3, (out) => {
        crackle(out, 0, MEET, 0.32, (t) => 150 + 900 * (t / MEET), (t) => 0.3 + 0.7 * t / MEET);
        crackle(out, 0.015, MEET - 0.015, 0.22, (t) => 100 + 700 * (t / MEET), () => 0.8);
        hiss(out, MEET, 0.25, 1.3, "high", 320, 0.7, hit(0.001, 0.05));
        hiss(out, MEET + 0.035, 0.2, 0.7, "band", 700, 0.8, hit(0.001, 0.05));
        const roll = (t) => hit(0.03, 0.34)(t) * (0.65 + 0.35 * Math.sin(t * 34) * Math.sin(t * 13));
        hiss(out, MEET, 1.15, 7, "low", (t) => 60 + 150 * Math.exp(-t / 0.3), 0.8, roll);
    }],
    // Two quick metal hits, high then low, and a spark fizz.
    stormstrike_hammers: [0.95, (out) => {
        hiss(out, 0, MEET, 0.5, "band", 650, 1.2, (t) => (t / MEET) ** 3);
        [[MEET - 0.035, 390], [MEET + 0.045, 260]].forEach(([at, base]) => {
            ring(out, at, base, METAL, 0.11, 0.17);
            hiss(out, at, 0.05, 0.9, "high", 1100, 0.7, hit(0.001, 0.012));
            add(out, at, 0.25, 0.6, ((osc, env) => (t) => osc(t) * env(t))(tone(78), hit(0.002, 0.07)));
        });
        crackle(out, MEET + 0.05, 0.55, 0.5, (t) => 700 * Math.exp(-t / 0.2), hit(0.005, 0.22));
    }, 0.7],
    // A lightning crack, then a sizzle that sputters with the mark.
    stormbrand_sear: [1.15, (out) => {
        hiss(out, 0, 0.2, 1.4, "high", 450, 0.7, hit(0.001, 0.045));
        add(out, 0, 0.45, 1.2, ((osc, env) => (t) => osc(t) * env(t))(
            tone((t) => 40 + 120 * Math.exp(-t / 0.04)), hit(0.002, 0.14)));
        crackle(out, 0, 0.3, 0.9, 900, hit(0.001, 0.1));
        // The same beat the mark flickers on (StormBrand.lua).
        const sputter = (t) => {
            const age = t + 0.06, beat = Math.floor(age / 0.06);
            const out_ = age > 0.4 && (beat * 7) % 5 === 0 ? 0.15 : 1;
            return out_ * Math.min(1, (1.1 - age) / 0.45) * Math.min(1, t / 0.05);
        };
        hiss(out, 0.06, 1.04, 0.42, "high", (t) => 2300 - 1100 * t, 0.9, sputter);
        crackle(out, 0.06, 1.04, 0.55, (t) => 260 - 180 * t, sputter);
    }],
    // A deep zap, then an electric hum that wavers and winds down.
    stormbrand_sigil: [1.15, (out) => {
        const zap = tone((t) => 45 + 420 * Math.exp(-t / 0.045), saw);
        const soften = filter("low", 1500, 0.7), env = hit(0.001, 0.09);
        add(out, 0, 0.35, 0.9, (t) => soften(zap(t), t) * env(t));
        hiss(out, 0, 0.1, 0.8, "high", 800, 0.7, hit(0.001, 0.025));
        const pitch = (t) => (74 - 32 * t) * (1 + 0.025 * Math.sin(t * 44));
        const low = tone(pitch, saw), up = tone((t) => pitch(t) * 2.01, saw);
        const body = filter("low", (t) => 1200 - 800 * t, 2.2);
        add(out, 0.05, 1.05, 0.5, (t) => body(low(t) + 0.6 * up(t), t)
            * Math.min(1, t / 0.06) * Math.min(1, (1.05 - t) / 0.55)
            * (0.75 + 0.25 * Math.sin(t * 2 * Math.PI * (17 - 8 * t))));
        crackle(out, 0.05, 0.9, 0.25, 90, hit(0.02, 0.4));
    }],
    // A dull crack and thud, then a low, soft toll with faint static.
    stormbrand_chime: [1.3, (out) => {
        hiss(out, 0, 0.12, 1.1, "high", 500, 0.7, hit(0.001, 0.035));
        crackle(out, 0, 0.15, 0.7, 800, hit(0.001, 0.05));
        add(out, 0, 0.5, 0.9, ((osc, env) => (t) => osc(t) * env(t))(
            tone((t) => 42 + 70 * Math.exp(-t / 0.05)), hit(0.003, 0.15)));
        ring(out, 0.012, 196, BELL, 0.3, 0.13);
        ring(out, 0.07, 294, BELL, 0.24, 0.05);
        crackle(out, 0.1, 1.0, 0.12, 120, hit(0.05, 0.4));
    }, 0.55],
    // Hearthstrings: ten seconds of harp over a growing fire. A string is struck
    // as each note lands (Hearthstrings.lua), then they strum up to the finish.
    hearthsong_cast: [11.2, (out) => {
        const roar = (t) => Math.min(1, t / 6) * Math.min(1, (10.6 - t) / 0.6) * (0.75 + 0.25 * Math.sin(t * 9) * Math.sin(t * 2.3));
        hiss(out, 0, 10.6, 0.9, "low", 260, 0.7, roar);
        crackle(out, 0.3, 9.8, 0.14, (t) => 6 + 5 * t, (t) => Math.min(1, t / 3));
        const tune = [62, 66, 69, 71, 69, 66, 67, 71, 74, 73, 69, 71, 67, 64, 66, 69, 74, 76, 73];
        tune.forEach((n, i) => pluck(out, 0.4 + i * 0.48 - LAG, n - 12, 0.9, 0.16));
        for (let i = 0; i < 10; i++) {
            const at = 0.95 + i * 0.92 - LAG, root = tune[(i * 2) % tune.length] - 12;
            [0, 7, 12].forEach((step, k) => pluck(out, at + k * 0.05, root + step - 12, 1.8, 0.3 - k * 0.06));
            crackle(out, at, 0.12, 0.3, 500, hit(0.001, 0.04));
        }
        [50, 57, 62, 66, 69, 74, 78, 81].forEach((n, i) => pluck(out, 8.95 + i * 0.12, n - 12, 1.8, 0.2));
    }, 0.7],
    // The fire flaring up and a low, full chord.
    hearthsong_home: [2.2, (out) => {
        hiss(out, 0, 1.2, 2.2, "low", (t) => 180 + 700 * Math.exp(-t / 0.25), 0.8, hit(0.05, 0.3));
        add(out, 0, 0.7, 0.8, ((osc, env) => (t) => osc(t) * env(t))(
            tone((t) => 42 + 60 * Math.exp(-t / 0.07)), hit(0.006, 0.2)));
        [38, 50, 57, 62, 66, 69].forEach((n, i) => pluck(out, 0.02 + i * 0.035, n, 2.1, 0.3 - i * 0.025));
        crackle(out, 0, 0.9, 0.25, (t) => 200 - 180 * t, hit(0.01, 0.35));
    }, 0.75],
};

// Writing them out ------------------------------------------------------------

function render([length, build, level = 0.85], index) {
    seed = 1009 + index * 7919;
    const out = new Float64Array(Math.round(length * RATE));
    build(out);
    const soften = filter("low", 3600, 0.7); // no sharp top end on any of them
    for (let i = 0; i < out.length; i++) out[i] = soften(out[i], i / RATE);
    // Level them to the same peak, rounding off the tops a little on the way.
    let peak = 0;
    for (const v of out) peak = Math.max(peak, Math.abs(v));
    const pcm = new Int16Array(out.length);
    const fade = Math.round(0.04 * RATE);
    for (let i = 0; i < out.length; i++) {
        const soft = Math.tanh(1.6 * out[i] / peak) / Math.tanh(1.6);
        pcm[i] = Math.round(soft * Math.min(1, (out.length - i) / fade) * level * 32767);
    }
    return pcm;
}

function mp3(pcm) {
    const encoder = new Mp3Encoder(1, RATE, 128);
    const parts = [];
    for (let i = 0; i < pcm.length; i += 1152) {
        parts.push(Buffer.from(encoder.encodeBuffer(pcm.subarray(i, i + 1152))));
    }
    parts.push(Buffer.from(encoder.flush()));
    return Buffer.concat(parts);
}

function wav(pcm) {
    const head = Buffer.alloc(44);
    head.write("RIFF", 0);
    head.writeUInt32LE(36 + pcm.length * 2, 4);
    head.write("WAVEfmt ", 8);
    head.writeUInt32LE(16, 16);
    head.writeUInt16LE(1, 20);
    head.writeUInt16LE(1, 22);
    head.writeUInt32LE(RATE, 24);
    head.writeUInt32LE(RATE * 2, 28);
    head.writeUInt16LE(2, 32);
    head.writeUInt16LE(16, 34);
    head.write("data", 36);
    head.writeUInt32LE(pcm.length * 2, 40);
    return Buffer.concat([head, Buffer.from(pcm.buffer)]);
}

// One row each, all on the same time scale, a line every 0.1 s.
function picture(all) {
    let jpeg;
    try { jpeg = require("../tests/node_modules/jpeg-js"); } catch { return; }
    const width = 900, row = 90;
    const data = Buffer.alloc(width * row * all.length * 4, 20);
    const put = (x, y, r, g, b) => {
        const i = (y * width + x) * 4;
        data[i] = r; data[i + 1] = g; data[i + 2] = b; data[i + 3] = 255;
    };
    all.forEach(([, pcm], n) => {
        const span = Math.max(1.3 * RATE, pcm.length); // a long sound is squeezed to fit
        for (let x = 0; x < width; x++) {
            const from = Math.floor(x / width * span), to = Math.floor((x + 1) / width * span);
            let top = 0;
            for (let i = from; i < to && i < pcm.length; i++) top = Math.max(top, Math.abs(pcm[i]) / 32767);
            const half = Math.round(top * (row / 2 - 4));
            const line = Math.floor(from / (RATE / 10)) !== Math.floor(to / (RATE / 10));
            for (let y = 0; y < row; y++) {
                if (Math.abs(y - row / 2) <= half) put(x, n * row + y, 120, 170, 255);
                else if (y === row - 1) put(x, n * row + y, 200, 200, 200);
                else if (line) put(x, n * row + y, 60, 60, 60);
            }
        }
    });
    const image = jpeg.encode({ data, width, height: row * all.length }, 90);
    fs.writeFileSync(path.join(previews, "special_sounds.jpg"), image.data);
}

fs.mkdirSync(previews, { recursive: true });
const all = Object.entries(SOUNDS).map(([name, sound], index) => {
    const pcm = render(sound, index);
    const file = mp3(pcm);
    fs.writeFileSync(path.join(media, name + ".mp3"), file);
    fs.writeFileSync(path.join(previews, name + ".wav"), wav(pcm));
    console.log(name, (pcm.length / RATE).toFixed(2) + " s", file.length + " bytes");
    return [name, pcm];
});
picture(all);
