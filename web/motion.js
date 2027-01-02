// Fades cards and map pictures in on scroll, and plays the gameplay videos while they are on screen.
// Does nothing for visitors who ask for reduced motion: everything is shown, videos wait for a press on play.
(function () {
  if (!window.IntersectionObserver || matchMedia("(prefers-reduced-motion: reduce)").matches) return;

  var reveal = new IntersectionObserver(function (entries) {
    var delay = 0;
    entries.forEach(function (e) {
      if (!e.isIntersecting) return;
      e.target.style.transitionDelay = delay + "ms";
      delay += 90;
      e.target.classList.add("shown");
      reveal.unobserve(e.target);
    });
  }, { threshold: 0.15 });
  document.querySelectorAll(".cards article, .maps figure").forEach(function (el) {
    el.classList.add("reveal");
    reveal.observe(el);
  });

  var play = new IntersectionObserver(function (entries) {
    entries.forEach(function (e) {
      var v = e.target;
      if (e.isIntersecting) {
        if (!v.dataset.stopped) v.play().catch(function () {});
      } else if (!v.paused) {
        v.dataset.leaving = "1";
        v.pause();
      }
    });
  }, { threshold: 0.4 });
  document.querySelectorAll("video").forEach(function (v) {
    // A pause by the visitor stays; a pause made because the video left the screen does not.
    v.addEventListener("pause", function () {
      if (v.dataset.leaving) delete v.dataset.leaving;
      else v.dataset.stopped = "1";
    });
    v.addEventListener("play", function () { delete v.dataset.stopped; });
    play.observe(v);
  });
})();
