// Hero video, the download bar, the screenshot viewer and the zoomable maps.
(function () {
  var $ = function (id) { return document.getElementById(id); };
  var all = function (sel, fn) { document.querySelectorAll(sel).forEach(fn); };

  // Hero video: plays by itself unless the visitor asks for reduced motion; the button stops or starts it.
  var video = $("hero-video"), toggle = $("hero-toggle");
  var wanted = !matchMedia("(prefers-reduced-motion: reduce)").matches, onScreen = true;
  function sync() {
    if (wanted && onScreen) video.play().catch(function () {});
    else video.pause();
    toggle.textContent = wanted ? "Pause video" : "Play video";
  }
  toggle.hidden = false;
  toggle.addEventListener("click", function () { wanted = !wanted; sync(); });
  sync();

  // The download bar shows once the big buttons at the top are out of sight.
  if (window.IntersectionObserver) {
    new IntersectionObserver(function (e) {
      onScreen = e[0].isIntersecting;
      sync();
    }).observe(video);
    new IntersectionObserver(function (e) {
      var gone = !e[0].isIntersecting && e[0].boundingClientRect.top < 0;
      $("dock").hidden = !gone;
      document.body.classList.toggle("docked", gone);
    }).observe(document.querySelector(".hero .downloads"));
  }

  if (!window.HTMLDialogElement) return;  // the links still open the pictures
  all("dialog [data-close]", function (b) {
    b.addEventListener("click", function () { b.closest("dialog").close(); });
  });

  // Screenshots
  var shots = Array.prototype.slice.call(document.querySelectorAll(".gallery a")), at = 0;
  var shotView = $("shot-view");
  function show(i) {
    at = (i + shots.length) % shots.length;
    $("shot-img").src = shots[at].href;
    $("shot-img").alt = shots[at].querySelector("img").alt;
    $("shot-caption").textContent = shots[at].dataset.caption + " (" + (at + 1) + " of " + shots.length + ")";
  }
  shots.forEach(function (a, i) {
    a.addEventListener("click", function (e) { e.preventDefault(); show(i); shotView.showModal(); });
  });
  all("[data-step]", function (b) {
    b.addEventListener("click", function () { show(at + Number(b.dataset.step)); });
  });
  shotView.addEventListener("keydown", function (e) {
    if (e.key === "ArrowLeft") show(at - 1);
    if (e.key === "ArrowRight") show(at + 1);
  });
  var swipe = null;
  $("shot-img").addEventListener("pointerdown", function (e) { swipe = e.clientX; });
  $("shot-img").addEventListener("pointerup", function (e) {
    if (swipe !== null && Math.abs(e.clientX - swipe) > 40) show(at + (e.clientX < swipe ? 1 : -1));
    swipe = null;
  });
  $("shot-img").draggable = false;
  $("shot-img").style.touchAction = "pan-y pinch-zoom";

  // Maps: the sheet is the picture at its own size, moved and scaled.
  var mapView = $("map-view"), stage = $("stage"), sheet = $("sheet");
  var W = 1, H = 1, s = 1, x = 0, y = 0, fitted = 1;
  function draw() {
    var w = stage.clientWidth, h = stage.clientHeight;
    // centred while smaller than the window, otherwise no gap at the edges
    x = W * s <= w ? (w - W * s) / 2 : Math.min(0, Math.max(w - W * s, x));
    y = H * s <= h ? (h - H * s) / 2 : Math.min(0, Math.max(h - H * s, y));
    sheet.style.transform = "translate(" + x + "px," + y + "px) scale(" + s + ")";
    sheet.style.setProperty("--s", s);
  }
  function zoom(factor, px, py) {
    if (px === undefined) { px = stage.clientWidth / 2; py = stage.clientHeight / 2; }
    var next = Math.min(4, Math.max(fitted, s * factor));
    x = px - (px - x) * next / s;
    y = py - (py - y) * next / s;
    s = next;
    draw();
  }
  function fit() {
    fitted = Math.min(stage.clientWidth / W, stage.clientHeight / H);
    s = fitted;
    draw();
  }
  all(".map-open", function (a) {
    a.addEventListener("click", function (e) {
      e.preventDefault();
      var map = MAPS[a.dataset.map], img = $("map-img");
      W = map.size[0]; H = map.size[1];
      sheet.style.width = W + "px";
      sheet.style.height = H + "px";
      img.src = a.href;
      img.alt = "Map of " + a.dataset.name;
      $("map-name").textContent = a.dataset.name;
      all("#sheet b", function (b) { b.remove(); });
      map.zones.forEach(function (z) {
        var b = document.createElement("b");
        b.style.cssText = "left:" + z[0] + "%;top:" + z[1] + "%;width:" + z[2] + "%;height:" + z[3] + "%";
        sheet.appendChild(b);
      });
      mapView.showModal();
      fit();
    });
  });
  all("[data-zoom]", function (b) {
    b.addEventListener("click", function () {
      if (b.dataset.zoom === "fit") fit();
      else zoom(b.dataset.zoom === "in" ? 1.5 : 1 / 1.5);
    });
  });
  function point(e) {
    var r = stage.getBoundingClientRect();
    return { x: e.clientX - r.left, y: e.clientY - r.top };
  }
  stage.addEventListener("wheel", function (e) {
    e.preventDefault();
    var p = point(e);
    zoom(Math.exp(-e.deltaY * (e.deltaMode ? 0.05 : 0.0015)), p.x, p.y);
  }, { passive: false });
  var fingers = new Map();
  stage.addEventListener("pointerdown", function (e) {
    stage.setPointerCapture(e.pointerId);
    fingers.set(e.pointerId, point(e));
  });
  stage.addEventListener("pointermove", function (e) {
    var was = fingers.get(e.pointerId);
    if (!was) return;
    var now = point(e);
    var other = null;
    fingers.forEach(function (p, id) { if (id !== e.pointerId && !other) other = p; });
    fingers.set(e.pointerId, now);
    if (!other) {
      x += now.x - was.x;
      y += now.y - was.y;
      draw();
      return;
    }
    // two fingers: follow their middle, and zoom by how far apart they are
    x += (now.x - was.x) / 2;
    y += (now.y - was.y) / 2;
    var before = Math.hypot(was.x - other.x, was.y - other.y);
    zoom(before ? Math.hypot(now.x - other.x, now.y - other.y) / before : 1, (now.x + other.x) / 2, (now.y + other.y) / 2);
  });
  ["pointerup", "pointercancel"].forEach(function (type) {
    stage.addEventListener(type, function (e) { fingers.delete(e.pointerId); });
  });
  mapView.addEventListener("keydown", function (e) {
    var move = { ArrowLeft: [80, 0], ArrowRight: [-80, 0], ArrowUp: [0, 80], ArrowDown: [0, -80] }[e.key];
    if (move) { e.preventDefault(); x += move[0]; y += move[1]; draw(); }
    else if (e.key === "+" || e.key === "=") zoom(1.5);
    else if (e.key === "-") zoom(1 / 1.5);
  });
  window.addEventListener("resize", function () { if (mapView.open) fit(); });
})();
