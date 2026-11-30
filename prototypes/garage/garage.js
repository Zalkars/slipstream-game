const byId = (id) => document.getElementById(id);
const garage = byId("garage");
const roster = byId("roster");
const model = byId("model");
const orbit = byId("orbit");
const room = byId("room");
const preview = room.parentElement;
const catalog = byId("catalog");
const catalogGrid = byId("catalog-grid");
const ability = byId("ability");
const drive = byId("drive");
const demoCanvas = byId("demo-canvas");
const demoProgress = byId("demo-progress");
const modelContext = model.getContext("2d");
const variants = [...document.querySelectorAll("button[data-layout]")];
const money = new Intl.NumberFormat("ru-RU");
const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
const initialCoins = 2400;
const framesPerSheet = 16;
const frameCount = 48;
const sheets = new Map();

let layout = "carousel";
let selectedIndex = 0;
let equippedIndex = 0;
let coins = initialCoins;
let owned = new Set([0]);
let rotation = 0;
let orbitDrag = null;
let rosterDrag = null;
let didDragRoster = false;
let demoRequest = 0;

function card(car) {
  const item = document.createElement("button");
  item.type = "button";
  item.className = "car-card";
  item.dataset.car = car.id;
  const image = document.createElement("img");
  image.src = "assets/thumb-" + car.id + ".webp";
  image.alt = "";
  image.draggable = false;
  const caption = document.createElement("div");
  const name = document.createElement("strong");
  name.textContent = car.name;
  const status = document.createElement("small");
  caption.append(name, status);
  item.append(image, caption);
  item.addEventListener("click", () => {
    if (item.parentElement === catalogGrid) catalog.close();
    selectCar(car.id);
  });
  return item;
}

const rosterCards = cars.map(card);
const catalogCards = cars.map(card);
roster.append(...rosterCards);
catalogGrid.append(...catalogCards);

function keepCarVisible(behavior = reducedMotion.matches ? "instant" : "smooth") {
  const active = rosterCards[selectedIndex];
  const viewport = roster.getBoundingClientRect();
  const item = active.getBoundingClientRect();
  if (selectedIndex === 0 && layout === "carousel") {
    roster.scrollTo({ left: 0, behavior });
    return;
  }
  if (layout === "carousel" && (item.left < viewport.left || item.right > viewport.right)) {
    roster.scrollBy({ left: item.left - viewport.left - (viewport.width - item.width) / 2, behavior });
  }
  if (layout === "list" && (item.top < viewport.top || item.bottom > viewport.bottom)) {
    roster.scrollBy({ top: item.top - viewport.top - (viewport.height - item.height) / 2, behavior });
  }
}

function showLayout(nextLayout) {
  layout = nextLayout;
  for (const button of variants) button.setAttribute("aria-pressed", button.dataset.layout === layout);
  garage.dataset.layout = layout;
  const isCurrent = layout === "current";
  byId("reference").hidden = !isCurrent;
  byId("wallet").hidden = isCurrent;
  byId("foot").hidden = isCurrent;
  garage.hidden = isCurrent;
  if (isCurrent) return;
  paintRoom(room, layout);
  keepCarVisible("instant");
}

function atlas(carIndex, group) {
  const key = carIndex * 3 + group;
  if (!sheets.has(key)) {
    const image = new Image();
    image.src = "assets/car-" + carIndex + "-" + group + ".webp";
    image.addEventListener("load", () => {
      if (carIndex === selectedIndex) drawModel();
    });
    sheets.set(key, image);
  }
  return sheets.get(key);
}

function drawModel() {
  const frame = ((Math.round(rotation) % frameCount) + frameCount) % frameCount;
  const group = Math.floor(frame / framesPerSheet);
  const image = atlas(selectedIndex, group);
  if (!image.complete || !image.naturalWidth) return;
  const slot = frame % framesPerSheet;
  const w = model.width;
  const h = model.height;
  modelContext.clearRect(0, 0, w, h);
  modelContext.drawImage(image, (slot % 4) * w, Math.floor(slot / 4) * h, w, h, 0, 0, w, h);
}

function selectCar(index) {
  const nextIndex = (index + cars.length) % cars.length;
  if (selectedIndex !== nextIndex) {
    selectedIndex = nextIndex;
    rotation = 0;
    modelContext.clearRect(0, 0, model.width, model.height);
  }
  for (let group = 0; group < 3; group++) atlas(selectedIndex, group);
  drawModel();
  renderInfo();
  keepCarVisible();
}

function renderInfo() {
  const car = cars[selectedIndex];
  const isOwned = owned.has(car.id);
  const isEquipped = equippedIndex === car.id;
  byId("car-name").textContent = car.name;
  byId("car-class").textContent = car.sub;
  byId("counter").textContent = String(car.id + 1).padStart(2, "0") + " / " + String(cars.length).padStart(2, "0");
  byId("coins").textContent = money.format(coins);
  byId("owned-count").textContent = "В гараже " + owned.size + " из " + cars.length;
  byId("perk-name").textContent = car.perk_name;
  byId("perk-desc").textContent = car.perk_desc;

  const ratings = [
    ["Скорость", car.kmh + " км/ч"],
    ["Разгон", car.ratings[1] + " / 10"],
    ["Манёвренность", car.ratings[2] + " / 10"]
  ];
  const metrics = ratings.map(([label, value], index) => {
    const metric = document.createElement("div");
    metric.className = "metric";
    const caption = document.createElement("span");
    caption.textContent = label;
    const number = document.createElement("strong");
    number.textContent = value;
    const meter = document.createElement("span");
    meter.className = "meter";
    meter.setAttribute("aria-hidden", "true");
    const fill = document.createElement("span");
    fill.style.width = (car.ratings[index] * 10) + "%";
    meter.append(fill);
    metric.append(caption, number, meter);
    return metric;
  });
  byId("stats").replaceChildren(...metrics);

  for (const cards of [rosterCards, catalogCards]) {
    cards.forEach((item, index) => {
      item.setAttribute("aria-pressed", index === selectedIndex);
      item.querySelector("small").textContent = index === equippedIndex ? "Выбрана" :
        owned.has(index) ? "В гараже" : money.format(cars[index].price) + " ◉";
    });
  }

  byId("availability").textContent = isEquipped ? "Ваша машина · выбрана" : isOwned ? "Ваша машина" : "Стоимость";
  byId("price").hidden = isOwned;
  byId("price-value").textContent = isOwned ? "" : money.format(car.price);
  const action = byId("action");
  action.disabled = !isOwned && coins < car.price;
  action.textContent = isEquipped ? "Поехали" : isOwned ? "Выбрать" : action.disabled ? "Не хватает монет" : "Купить";
}

function useSelectedCar() {
  const car = cars[selectedIndex];
  if (equippedIndex === car.id) {
    byId("drive-title").textContent = car.name + " готова к заезду";
    drive.showModal();
    return;
  }
  if (!owned.has(car.id)) {
    if (coins < car.price) return;
    coins -= car.price;
    owned.add(car.id);
  }
  equippedIndex = car.id;
  renderInfo();
  byId("announce").textContent = car.name + " выбрана";
}

function startDemo() {
  cancelAnimationFrame(demoRequest);
  const car = cars[selectedIndex];
  const duration = 4000;
  if (reducedMotion.matches) {
    paintDemo(demoCanvas, car, 1);
    demoProgress.value = 1;
    return;
  }
  const started = performance.now();
  const tick = (now) => {
    const progress = Math.min((now - started) / duration, 1);
    paintDemo(demoCanvas, car, progress);
    demoProgress.value = progress;
    if (progress < 1) demoRequest = requestAnimationFrame(tick);
  };
  paintDemo(demoCanvas, car, 0);
  demoProgress.value = 0;
  demoRequest = requestAnimationFrame(tick);
}

for (const button of variants) button.addEventListener("click", () => showLayout(button.dataset.layout));
byId("previous").addEventListener("click", () => selectCar(selectedIndex - 1));
byId("next").addEventListener("click", () => selectCar(selectedIndex + 1));
byId("action").addEventListener("click", useSelectedCar);
byId("portrait-toggle").addEventListener("click", (event) => {
  const enabled = byId("shell").classList.toggle("portrait");
  event.currentTarget.setAttribute("aria-pressed", enabled);
  requestAnimationFrame(() => keepCarVisible("instant"));
});
byId("catalog-button").addEventListener("click", () => {
  catalog.showModal();
  catalogCards[selectedIndex].focus();
});
byId("perk").addEventListener("click", () => {
  const car = cars[selectedIndex];
  byId("ability-title").textContent = car.perk_name;
  byId("ability-description").textContent = car.perk_desc;
  ability.showModal();
  startDemo();
});
byId("replay").addEventListener("click", startDemo);
ability.addEventListener("close", () => {
  if (!ability.open) cancelAnimationFrame(demoRequest);
});
for (const button of document.querySelectorAll("[data-close]")) {
  button.addEventListener("click", () => button.closest("dialog").close());
}
byId("reset").addEventListener("click", () => {
  coins = initialCoins;
  owned = new Set([0]);
  equippedIndex = 0;
  selectCar(0);
  byId("announce").textContent = "Тестовые покупки сброшены";
});

orbit.addEventListener("pointerdown", (event) => {
  if (!event.isPrimary || event.button !== 0) return;
  orbitDrag = { id: event.pointerId, x: event.clientX, rotation };
  orbit.setPointerCapture(event.pointerId);
});
orbit.addEventListener("pointermove", (event) => {
  if (orbitDrag?.id !== event.pointerId) return;
  rotation = orbitDrag.rotation - (event.clientX - orbitDrag.x) / 7;
  drawModel();
});
orbit.addEventListener("lostpointercapture", () => { orbitDrag = null; });
orbit.addEventListener("keydown", (event) => {
  if (event.key !== "ArrowLeft" && event.key !== "ArrowRight") return;
  event.preventDefault();
  event.stopPropagation();
  rotation += event.key === "ArrowLeft" ? 1 : -1;
  drawModel();
});
document.addEventListener("keydown", (event) => {
  if (garage.hidden || document.querySelector("dialog[open]") || event.altKey || event.ctrlKey || event.metaKey) return;
  if (event.key !== "ArrowLeft" && event.key !== "ArrowRight") return;
  event.preventDefault();
  selectCar(selectedIndex + (event.key === "ArrowLeft" ? -1 : 1));
});

roster.addEventListener("pointerdown", (event) => {
  didDragRoster = false;
  if (layout !== "carousel" || event.pointerType !== "mouse" || event.button !== 0) return;
  rosterDrag = { id: event.pointerId, x: event.clientX, scroll: roster.scrollLeft };
});
roster.addEventListener("pointermove", (event) => {
  if (rosterDrag?.id !== event.pointerId || !event.buttons) return;
  const delta = event.clientX - rosterDrag.x;
  if (!didDragRoster && Math.abs(delta) < 6) return;
  if (!didDragRoster) roster.setPointerCapture(event.pointerId);
  didDragRoster = true;
  roster.classList.add("dragging");
  roster.scrollLeft = rosterDrag.scroll - delta;
});
function releaseRoster() {
  rosterDrag = null;
  roster.classList.remove("dragging");
}
roster.addEventListener("pointerup", releaseRoster);
roster.addEventListener("lostpointercapture", releaseRoster);
roster.addEventListener("click", (event) => {
  if (!didDragRoster || !event.detail) return;
  event.stopPropagation();
  didDragRoster = false;
}, true);

new ResizeObserver(() => {
  if (garage.hidden) return;
  paintRoom(room, layout);
  keepCarVisible("instant");
}).observe(preview);
selectCar(0);

