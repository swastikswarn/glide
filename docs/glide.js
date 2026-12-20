const trail = document.getElementById("trail");
const pointer = document.getElementById("pointer");
const caption = document.getElementById("caption");
const trailCtx = trail.getContext("2d");
const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
const stopA = document.querySelector(".stop-a");
const stopB = document.querySelector(".stop-b");

const moods = {
  listening: ["#4dd6ff", "#3d8fff", "Listening"],
  working: ["#7d5cff", "#f266d9", "Working"],
  hearing: ["#59f2bf", "#4dd6ff", "Hearing you"],
};

const sparks = [];
const history = [];
let x = 0;
let y = 0;
let last = 0;
let mood = "listening";

function resize() {
  trail.width = innerWidth * devicePixelRatio;
  trail.height = innerHeight * devicePixelRatio;
  trailCtx.setTransform(devicePixelRatio, 0, 0, devicePixelRatio, 0, 0);
  if (!x) {
    x = innerWidth / 2;
    y = innerHeight * 0.52;
  }
}

function anchor(id) {
  const box = document.getElementById(id).getBoundingClientRect();
  const rightSide = box.right + 42;
  const xPos = rightSide < innerWidth - 28 ? rightSide : Math.max(28, box.left - 36);
  return { x: xPos, y: box.top + box.height / 2 };
}

function waypoints() {
  const hero = innerWidth < 900
    ? { x: innerWidth - 52, y: Math.min(innerHeight - 80, document.querySelector(".hero-icon").getBoundingClientRect().top - 36) }
    : { x: innerWidth * 0.58, y: innerHeight * 0.62 };
  return [
    { ...hero, at: 0, mood: "listening", say: "Say it. Glide does it." },
    { ...anchor("dmg-shot"), at: document.getElementById("download").offsetTop, mood: "working", say: "Install Glide on Mac or Windows" },
    { ...anchor("meet-shot"), at: document.getElementById("meet").offsetTop, mood: "working", say: "Paste your Gemini key" },
    { ...anchor("studio"), at: document.getElementById("key").offsetTop, mood: "working", say: "Create a Gemini key" },
    { ...anchor("perm-shot"), at: document.getElementById("allow").offsetTop, mood: "working", say: "Allow the three permissions" },
    { ...anchor("talk-hud"), at: document.getElementById("talk").offsetTop, mood: "hearing", say: "Listening for what you want" },
  ];
}

function currentStep(time) {
  const points = waypoints();
  const yScroll = scrollY + innerHeight * 0.35;
  let i = 0;
  while (i < points.length - 2 && yScroll > points[i + 1].at) i += 1;
  const start = points[i].at;
  const end = Math.max(start + 1, points[i + 1].at);
  const f = Math.min(1, Math.max(0, (yScroll - start) / (end - start)));
  const ease = f * f * (3 - 2 * f);
  const a = points[i];
  const b = points[i + 1];
  const idle = scrollY < 24 ? Math.sin(time / 700) * 8 : 0;
  return {
    x: a.x + (b.x - a.x) * ease,
    y: a.y + (b.y - a.y) * ease + idle,
    mood: ease < 0.5 ? a.mood : b.mood,
    say: ease < 0.5 ? a.say : b.say,
  };
}

function setMood(next, say) {
  if (mood !== next) {
    mood = next;
    pointer.dataset.mood = next;
    stopA.setAttribute("stop-color", moods[next][0]);
    stopB.setAttribute("stop-color", moods[next][1]);
  }
  if (caption.textContent !== say) caption.textContent = say;
}

function drawTrail() {
  trailCtx.clearRect(0, 0, innerWidth, innerHeight);
  if (history.length > 1) {
    trailCtx.lineCap = "round";
    trailCtx.lineJoin = "round";
    for (let i = 1; i < history.length; i++) {
      const t = i / history.length;
      const color = mood === "working" ? "196, 140, 255" : mood === "hearing" ? "120, 240, 210" : "120, 200, 255";
      trailCtx.strokeStyle = `rgba(${color}, ${t * 0.7})`;
      trailCtx.lineWidth = 1 + t * 5;
      trailCtx.beginPath();
      trailCtx.moveTo(history[i - 1].x + 16, history[i - 1].y + 16);
      trailCtx.lineTo(history[i].x + 16, history[i].y + 16);
      trailCtx.stroke();
    }
  }
  for (let i = sparks.length - 1; i >= 0; i--) {
    const spark = sparks[i];
    spark.life -= 0.035;
    spark.x += spark.vx;
    spark.y += spark.vy;
    if (spark.life <= 0) {
      sparks.splice(i, 1);
      continue;
    }
    trailCtx.globalAlpha = spark.life;
    trailCtx.fillStyle = spark.hot ? "#ffffff" : moods[mood][0];
    trailCtx.beginPath();
    trailCtx.arc(spark.x, spark.y, spark.r * spark.life, 0, Math.PI * 2);
    trailCtx.fill();
  }
  trailCtx.globalAlpha = 1;
}

function placeCaption() {
  const width = caption.offsetWidth || 180;
  const height = caption.offsetHeight || 36;
  let left = x + 44;
  let top = y + 10;
  if (left + width > innerWidth - 12) left = Math.max(12, x - width - 10);
  if (top + height > innerHeight - 12) top = Math.max(12, y - height - 8);
  caption.style.left = `${left}px`;
  caption.style.top = `${top}px`;
  caption.classList.add("show");
}

function movePointer(time) {
  const target = currentStep(time);
  const dt = last ? Math.min(0.05, (time - last) / 1000) : 1 / 60;
  last = time;
  const part = 1 - Math.exp(-dt / 0.08);
  const dx = target.x - x;
  const dy = target.y - y;
  x += dx * part;
  y += dy * part;
  history.push({ x, y });
  if (history.length > 16) history.shift();
  if (Math.hypot(dx, dy) > 1.4) {
    sparks.push({
      x: x + 16,
      y: y + 16,
      vx: (Math.random() - 0.5) * 0.7,
      vy: (Math.random() - 0.5) * 0.7,
      r: Math.random() * 2.2 + 1,
      life: 1,
      hot: Math.random() > 0.65,
    });
  }
  pointer.style.left = `${x}px`;
  pointer.style.top = `${y}px`;
  setMood(target.mood, target.say);
  placeCaption();
}

function tick(time) {
  movePointer(time);
  drawTrail();
  if (!reduceMotion) requestAnimationFrame(tick);
}

function reveal() {
  const items = document.querySelectorAll(".reveal");
  if (!("IntersectionObserver" in window)) {
    items.forEach((item) => item.classList.add("in"));
    return;
  }
  const watch = new IntersectionObserver((entries) => {
    for (const entry of entries) {
      if (entry.isIntersecting) {
        entry.target.classList.add("in");
        watch.unobserve(entry.target);
      }
    }
  }, { threshold: 0.18 });
  items.forEach((item) => watch.observe(item));
}

function cycleTalk() {
  const lines = [...document.querySelectorAll(".talk-panel li")];
  if (!lines.length) return;
  let i = 0;
  const show = () => {
    lines.forEach((line, n) => line.classList.toggle("on", n === i));
    i = (i + 1) % lines.length;
  };
  show();
  if (!reduceMotion) setInterval(show, 2200);
}

resize();
reveal();
cycleTalk();
if (reduceMotion) {
  pointer.style.display = "none";
  caption.style.display = "none";
} else {
  tick(0);
}
addEventListener("resize", resize);
