// Landing page behaviour: scroll reveal, and pausing the hero animation when it's off screen.
// No tracking, no network requests, nothing stored. Without this file (or with reduced motion)
// everything is simply visible.
(function () {
  var root = document.documentElement;
  var reduced = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var items = Array.prototype.slice.call(document.querySelectorAll('.reveal'));

  function showAll() {
    items.forEach(function (el) { el.classList.add('in'); });
  }

  if (reduced || !('IntersectionObserver' in window)) {
    showAll();
  } else {
    var reveal = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) {
          entry.target.classList.add('in');
          reveal.unobserve(entry.target);
        }
      });
    }, { rootMargin: '0px 0px -8% 0px', threshold: 0.12 });
    items.forEach(function (el) { reveal.observe(el); });

    var art = document.querySelector('.hero-art');
    if (art) {
      new IntersectionObserver(function (entries) {
        art.classList.toggle('paused', !entries[0].isIntersecting);
      }).observe(art);
    }
  }

  // Anything still hidden when printing or after a jump to an anchor should show.
  window.addEventListener('beforeprint', showAll);
  if (location.hash) showAll();
  root.classList.add('ready');
})();
