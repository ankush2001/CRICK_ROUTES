// Runs first on the landing page, before anything is drawn (a classic, blocking script on
// purpose, and tiny). Two jobs:
// 1. Old live-score links. The app shares `https://<site>/?m=<match code>`, and links already
//    sent must keep working, so a visit to `/` with `?m=` goes straight to the follow page at
//    `/follow`, keeping the query. Firebase Hosting can't redirect on a query string, so it's
//    done here. `replace` keeps the landing page out of the back button.
// 2. Mark the page as having JavaScript, so scroll-reveal styles only hide content when the
//    script that shows it again can run.
(function () {
  var search = location.search || '';
  if (/[?&]m=/.test(search)) {
    location.replace('/follow' + search + (location.hash || ''));
    return;
  }
  document.documentElement.classList.add('js');
})();
