const roomThemes = {
  carousel: { wall: "#24243c", floor: "#252331", near: "#11141c", warm: "#ff9562", cool: "#98a3ff" },
  list: { wall: "#193541", floor: "#20343d", near: "#101821", warm: "#ffd085", cool: "#62d9e8" },
  showcase: { wall: "#402635", floor: "#35232c", near: "#15141b", warm: "#ff8f5b", cool: "#d0a4ff" }
};

function paintRoom(canvas, theme) {
  const { width, height } = canvas.getBoundingClientRect();
  if (!width || !height) return;
  const scale = Math.min(devicePixelRatio, 2);
  canvas.width = Math.round(width * scale);
  canvas.height = Math.round(height * scale);
  const g = canvas.getContext("2d");
  g.setTransform(canvas.width / 1000, 0, 0, canvas.height / 560, 0, 0);
  const { wall, floor, near, warm, cool } = roomThemes[theme];
  const horizon = 294;
  const polygon = (color, points) => {
    g.fillStyle = color;
    g.beginPath();
    points.forEach(([x, y], index) => index ? g.lineTo(x, y) : g.moveTo(x, y));
    g.closePath();
    g.fill();
  };
  const line = (color, weight, ...points) => {
    g.strokeStyle = color;
    g.lineWidth = weight;
    g.beginPath();
    points.forEach(([x, y], index) => index ? g.lineTo(x, y) : g.moveTo(x, y));
    g.stroke();
  };
  const glow = (x, y, radius, color, alpha, stretch = 1) => {
    g.save();
    g.translate(x, y);
    g.scale(stretch, 1);
    const gradient = g.createRadialGradient(0, 0, 0, 0, 0, radius);
    gradient.addColorStop(0, color + alpha);
    gradient.addColorStop(.43, color + "25");
    gradient.addColorStop(1, color + "00");
    g.fillStyle = gradient;
    g.fillRect(-radius, -radius, radius * 2, radius * 2);
    g.restore();
  };

  const wallLight = g.createLinearGradient(0, 0, 0, horizon);
  wallLight.addColorStop(0, "#121621");
  wallLight.addColorStop(.66, wall);
  wallLight.addColorStop(1, "#111521");
  g.fillStyle = wallLight;
  g.fillRect(0, 0, 1000, 560);
  glow(182, 212, 218, warm, "8c", 1.38);
  glow(861, 209, 236, cool, "88", 1.22);
  polygon("#10141dd9", [[169,83],[833,83],[753,145],[249,145]]);
  polygon("#181d29ce", [[249,145],[753,145],[753,294],[249,294]]);
  for (const x of [285, 443, 600, 715]) {
    line("#ffffff17", 1, [x, 146], [x, 290]);
    line("#0e1423b0", 2, [x + 3, 146], [x + 3, 290]);
  }
  line("#ffffff24", 2, [249, 145], [753, 145]);
  line("#00000055", 3, [249, 227], [753, 227]);
  line("#c7d0e52a", 2, [250, 230], [753, 230]);
  const pillars = [
    [[104,104],[136,104],[226,294],[188,294]],
    [[222,115],[239,115],[285,294],[266,294]],
    [[817,111],[842,111],[756,294],[736,294]],
    [[916,90],[947,90],[868,294],[824,294]]
  ];
  pillars.forEach((points, i) => {
    polygon(i % 2 ? "#171c29d9" : "#262a36", points);
    line("#d5d9ed40", 1.7, points[0], points[3]);
    line("#01050c99", 3, points[1], points[2]);
  });

  const floorLight = g.createLinearGradient(0, horizon, 0, 560);
  floorLight.addColorStop(0, near);
  floorLight.addColorStop(.32, floor);
  floorLight.addColorStop(1, near);
  g.fillStyle = floorLight;
  g.fillRect(0, horizon, 1000, 560 - horizon);
  glow(137, 332, 112, warm, "68", 2.9);
  glow(881, 340, 145, cool, "67", 2.5);
  for (const x of [-420,-100,175,390,612,834,1100,1420]) {
    line("#a3acc422", 1.5, [500 + (x - 500) * .37, horizon], [x, 560]);
  }
  for (const y of [310,336,379,453,550]) line("#cfd9f327", 1, [0,y], [1000,y]);
  line("#10121d", 9, [0,294], [1000,294]);
  line("#746e83a5", 1.5, [0,299], [1000,299]);
  line(warm + "79", 2.4, [287, 325], [154, 454], [224,454]);
  line(cool + "7f", 2.4, [710, 325], [846, 454], [776,454]);

  const lamps = [
    { color: warm, points: [[19,253],[159,253],[246,268]] },
    { color: cool, points: [[751,269],[837,253],[984,253]] },
    { color: warm, points: [[12,112],[151,112],[242,144]] },
    { color: cool, points: [[757,144],[853,112],[986,112]] }
  ];
  for (const { color, points } of lamps) {
    line(color + "25", 14, ...points);
    line(color + "5c", 7, ...points);
    line(color, 2.4, ...points);
  }

  let seed = 107;
  for (let dot = 0; dot < 6400; dot++) {
    seed = (Math.imul(1664525, seed) + 1013904223) >>> 0;
    const x = seed % 1000;
    const y = (seed >>> 12) % 560;
    g.fillStyle = dot % 3 ? "#05070b22" : "#f0e3ff17";
    g.fillRect(x, y, dot % 4 + 1, 1);
  }
  const vignette = g.createRadialGradient(500, 300, 153, 500, 300, 570);
  vignette.addColorStop(0, "#0e0e1500");
  vignette.addColorStop(1, "#0b0e18b0");
  g.fillStyle = vignette;
  g.fillRect(0, 0, 1000, 560);
  const topShade = g.createLinearGradient(0, 0, 0, 160);
  topShade.addColorStop(0, "#080a1294");
  topShade.addColorStop(1, "#080a1200");
  g.fillStyle = topShade;
  g.fillRect(0, 0, 1000, 160);
}

const demoCues = {
  compact: ["УЗКИЙ ПРОСВЕТ", "ХИТБОКС −12%"],
  taxi_magnet: ["МОНЕТЫ НА СОСЕДНЕЙ ПОЛОСЕ", "МОНЕТЫ ПРИТЯНУТЫ · ДОХОД +35%"],
  wide_cutin: ["ОКНО ОБГОНА +45%", "ПОДРЕЗ · НИТРО +25%"],
  all_weather: ["ЛУЖА И МАШИНА ВПЕРЕДИ", "НИТРО ЗАРЯЖАЕТСЯ · ТРАФИК УХОДИТ"],
  ram_nitro: ["НИТРО АКТИВНО", "ТАРАН · +250 ОЧКОВ"],
  extra_tank: ["СТАРТ С ДВУМЯ ЗАРЯДАМИ", "ДОПОЛНИТЕЛЬНЫЙ БАЛЛОН · 4 ИЗ 4"],
  carbon_brakes: ["ТОРМОЖЕНИЕ", "МЕНЬШЕ НАГРЕВ · РОГАТКА БЫСТРЕЕ"],
  regen_brake: ["ТОРМОЖЕНИЕ", "РЕКУПЕРАЦИЯ · ЗАРЯД НИТРО"],
  hyperdrive: ["298 КМ/Ч", "ВЫШЕ 310 КМ/Ч · ОЧКИ ×2"]
};

function paintDemo(canvas, car, time) {
  const g = canvas.getContext("2d");
  const type = car.perk_id;
  const done = time >= .5;
  const clamp = (value) => Math.min(1, Math.max(0, value));
  const transition = clamp((time - .25) / .45);
  const mix = (a, b, t) => a + (b - a) * t;

  g.fillStyle = "#171e2b";
  g.fillRect(0, 0, 480, 296);
  g.fillStyle = "#2a3240";
  g.fillRect(74, 0, 332, 296);
  g.fillStyle = "#f7b575";
  for (const x of [75, 403]) g.fillRect(x, 0, 2, 296);
  g.fillStyle = "#aab2bb57";
  for (const x of [157,240,323]) {
    for (let y = -45 + (time * 460) % 45; y < 296; y += 45) g.fillRect(x, y, 2, 23);
  }

  const vehicle = (x, y, color, width = 34, player = false) => {
    g.fillStyle = "#101322a6";
    g.beginPath(); g.roundRect(x - width / 2 + 3, y - 28, width, 62, 6); g.fill();
    g.fillStyle = "#11131a";
    for (const dx of [-width / 2 - 2, width / 2 - 4]) {
      g.fillRect(x + dx, y - 21, 6, 14);
      g.fillRect(x + dx, y + 10, 6, 14);
    }
    g.fillStyle = color;
    g.beginPath(); g.roundRect(x - width / 2, y - 30, width, 60, 6); g.fill();
    g.fillStyle = "#152539";
    g.fillRect(x - width / 2 + 4, y - 13, width - 8, 10);
    g.fillRect(x - width / 2 + 5, y + 12, width - 10, 7);
    g.fillStyle = player ? "#fff1b5" : "#e5ecf6";
    g.fillRect(x - width / 2 + 2, y - 27, 6, 3);
    g.fillRect(x + width / 2 - 8, y - 27, 6, 3);
    g.fillStyle = "#ff6b61";
    g.fillRect(x - width / 2 + 2, y + 24, 6, 3);
    g.fillRect(x + width / 2 - 8, y + 24, 6, 3);
  };
  const bar = (x, y, label, amount, color) => {
    g.fillStyle = "#121724";
    g.fillRect(x, y, 134, 27);
    g.font = "bold 11px system-ui";
    g.fillStyle = "#edf0f4";
    g.fillText(label, x + 9, y + 13);
    g.fillStyle = "#51586a";
    g.fillRect(x + 9, y + 18, 116, 3);
    g.fillStyle = color;
    g.fillRect(x + 9, y + 18, 116 * amount, 3);
  };

  let x = 200;
  let y = 203;
  if (type === "compact") {
    vehicle(161, mix(75, 226, transition), "#596676", 39);
    vehicle(239, mix(75, 226, transition), "#586f9b", 39);
    g.strokeStyle = "#ffdf9d";
    g.setLineDash([4, 3]);
    g.strokeRect(x - 16, y - 33, 32, 66);
    g.setLineDash([]);
  }
  if (type === "taxi_magnet") {
    for (let i = 0; i < 4; i++) {
      const progress = clamp(transition * 1.4 - i * .13);
      if (progress >= 1) continue;
      g.fillStyle = "#ffd47a";
      g.beginPath(); g.arc(mix(282, x, progress), mix(95 + i * 25, y, progress), 5, 0, Math.PI * 2); g.fill();
    }
  }
  if (type === "wide_cutin") {
    x = mix(281, 200, transition);
    y = mix(202, 111, transition);
    vehicle(200, 183, "#65718c");
    g.fillStyle = "#78f1c23a";
    g.fillRect(177, 77, 46, 76);
    g.strokeStyle = "#78f1c2";
    g.strokeRect(177, 77, 46, 76);
  }
  if (type === "all_weather") {
    g.fillStyle = "#3c91bdac";
    g.beginPath(); g.ellipse(200, mix(113, 250, transition), 35, 21, 0, 0, Math.PI * 2); g.fill();
    g.fillStyle = "#ffe7a255";
    g.beginPath(); g.moveTo(188, 174); g.lineTo(135, 35); g.lineTo(265, 35); g.lineTo(212, 174); g.fill();
    vehicle(mix(200, 284, transition), 90, "#677a9a");
    bar(12, 48, "НИТРО", mix(.12, .75, transition), "#74dafc");
  }
  if (type === "ram_nitro") {
    y = mix(217, 148, transition);
    vehicle(mix(200, 293, clamp((time - .5) * 3)), 99, "#65718c");
    const jet = g.createLinearGradient(0, y + 23, 0, y + 83);
    jet.addColorStop(0, "#86e8ff");
    jet.addColorStop(1, "#3d70ff00");
    g.fillStyle = jet;
    g.fillRect(x - 8, y + 26, 16, 52);
    if (done && time < .82) {
      for (let i = 0; i < 14; i++) {
        const angle = i * .73;
        const radius = (time - .48) * (70 + i * 4);
        g.fillStyle = i % 2 ? "#ffcb76" : "#fc754b";
        g.fillRect(208 + Math.cos(angle) * radius, 124 + Math.sin(angle) * radius, 4, 2);
      }
    }
  }
  if (type === "extra_tank") {
    for (let i = 0; i < 4; i++) {
      g.fillStyle = i < 2 + Math.floor(transition * 2.01) ? "#8adffb" : "#525a6a";
      g.beginPath(); g.roundRect(104 + i * 72, 72, 52, 19, 4); g.fill();
    }
  }
  if (type === "carbon_brakes" || type === "regen_brake") {
    g.fillStyle = "#f9706240";
    g.fillRect(x - 17, y + 22, 34, 44);
    if (type === "carbon_brakes") {
      bar(12, 55, "НАГРЕВ", mix(.09, .35, transition), "#ffc081");
      bar(12, 89, "РОГАТКА", mix(.15, .93, transition), "#82e7bb");
    } else {
      bar(12, 55, "НИТРО", mix(.10, .92, transition), "#74e3ff");
      g.strokeStyle = "#80dcfb";
      g.beginPath(); g.arc(x, y, 40 + (time * 50) % 12, 0, Math.PI * 2); g.stroke();
    }
  }
  if (type === "hyperdrive") {
    y = mix(220, 141, transition);
    for (let i = 0; i < 12; i++) {
      g.fillStyle = done ? "#ffa877a0" : "#ccccdd42";
      g.fillRect(87 + i * 27, (i * 43 + time * 850) % 265, 2, 18 + i % 3 * 8);
    }
    vehicle(281, mix(126, 244, transition), "#71859d");
  }

  vehicle(x, y, car.color, 30, true);
  g.fillStyle = "#111623ef";
  g.fillRect(0, 258, 480, 38);
  g.textAlign = "center";
  g.font = "700 15px system-ui";
  g.fillStyle = done ? "#ffc395" : "#ecf0f6";
  g.fillText(demoCues[type][Number(done)], 240, 282);
  g.textAlign = "start";
}
