(function () {
  'use strict';

  document.querySelectorAll('[data-copy-target]').forEach(function (button) {
    button.addEventListener('click', function () {
      var target = document.getElementById(button.getAttribute('data-copy-target'));
      if (!target) return;

      var value = target.textContent.trim();
      navigator.clipboard.writeText(value).then(function () {
        var original = button.textContent;
        button.textContent = '已复制';
        window.setTimeout(function () { button.textContent = original; }, 1600);
      }).catch(function () {
        button.textContent = '请手动复制';
      });
    });
  });
}());
