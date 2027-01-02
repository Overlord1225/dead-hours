// Fades cards and map pictures in on scroll.
// Does nothing for visitors who ask for reduced motion: everything is shown.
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
})();
