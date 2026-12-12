/* Supermama request form for a partner website. Usage:
 *   <script src="https://super.anacan.az/widget/embed.js" async></script>
 *   <div data-supermama-form data-lang="az"></div>
 * Adds a sandboxed iframe from super.anacan.az; the form, consent and sending all happen inside it. */
(function () {
  var ORIGIN = 'https://super.anacan.az';
  function mount(el) {
    if (el.getAttribute('data-sm-mounted')) return;
    el.setAttribute('data-sm-mounted', '1');
    var lang = (el.getAttribute('data-lang') || document.documentElement.lang || 'az').slice(0, 2).toLowerCase();
    var frame = document.createElement('iframe');
    frame.src = ORIGIN + '/supermama-widget.html?lang=' + encodeURIComponent(lang);
    frame.title = 'Supermama';
    frame.loading = 'lazy';
    frame.setAttribute('sandbox', 'allow-scripts allow-same-origin allow-forms allow-popups');
    frame.referrerPolicy = 'strict-origin';
    frame.style.cssText = 'width:100%;max-width:520px;border:0;height:640px;display:block;';
    el.appendChild(frame);
    window.addEventListener('message', function (event) {
      if (event.origin !== ORIGIN || event.source !== frame.contentWindow) return;
      var data = event.data || {};
      if (data.type === 'supermama-widget-height' && typeof data.height === 'number') {
        frame.style.height = Math.min(Math.max(data.height, 200), 2000) + 'px';
      }
    });
  }
  function run() {
    var nodes = document.querySelectorAll('[data-supermama-form]');
    for (var i = 0; i < nodes.length; i++) mount(nodes[i]);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', run); else run();
})();
