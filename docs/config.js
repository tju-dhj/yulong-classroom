// Public configuration only. NEVER put a secret/service_role key here.
window.YULONG_CONFIG = {
  url: 'https://kbwjbdevqmwfqvlycyep.supabase.co',
  publishableKey: 'sb_publishable_KwGq6pK97EtwKgFlEpkEuw_BPp1fGnp',
  teacherEmail: 'teacher@yulong.example.com',
  groupDomain: 'yulong.example.com'
};

/*
 * Role-aware login fallback.
 * The existing page performs the post-login classroom initialization.
 * This handler signs in, validates the role through yulong_request, then reloads
 * so the page's normal session-restoration path can enter the classroom.
 */
(function () {
  'use strict';

  function el(id) { return document.getElementById(id); }
  function message(text) {
    var node = el('loginMessage');
    if (node) node.textContent = text;
  }

  function loadSupabaseSdk() {
    if (window.supabase && window.supabase.createClient) return Promise.resolve();
    if (window.__yulongSdkPromise) return window.__yulongSdkPromise;

    window.__yulongSdkPromise = (async function () {
      var urls = [
        'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/dist/umd/supabase.js',
        'https://unpkg.com/@supabase/supabase-js@2/dist/umd/supabase.js'
      ];

      for (var i = 0; i < urls.length; i++) {
        try {
          await new Promise(function (resolve, reject) {
            var script = document.createElement('script');
            var timer = setTimeout(function () {
              script.remove();
              reject(new Error('SDK 加载超时'));
            }, 10000);
            script.src = urls[i];
            script.onload = function () {
              clearTimeout(timer);
              resolve();
            };
            script.onerror = function () {
              clearTimeout(timer);
              script.remove();
              reject(new Error('SDK 网络加载失败'));
            };
            document.head.appendChild(script);
          });
          if (window.supabase && window.supabase.createClient) return;
        } catch (e) {
          // Try the fallback CDN.
        }
      }
      window.__yulongSdkPromise = null;
      throw new Error('Supabase 登录组件加载失败。请检查网络，或切换手机热点后重试。');
    })();

    return window.__yulongSdkPromise;
  }

  function setup() {
    var role = /(?:^|\/)teacher\.html$/i.test(location.pathname) ? 'teacher' : 'student';
    var form = el('coverLogin');
    var title = el('loginTitle');
    var groupLabel = el('groupLabel');
    var groupSelect = el('groupSelect');
    var pinLabel = el('pinLabel');
    var pin = el('teacherPin');
    var button = el('loginButton');
    var switchRole = el('switchRole');
    var note = el('localModeNote');

    if (!form || !groupSelect || !pin || !button) {
      message('登录页面结构不完整，请刷新页面或联系管理员。');
      return;
    }

    pin.hidden = false;
    pin.required = true;
    pin.autocomplete = 'current-password';
    pinLabel.hidden = false;
    switchRole.hidden = false;

    if (role === 'teacher') {
      title.textContent = '教师版 · 云端课堂';
      groupLabel.hidden = true;
      groupSelect.hidden = true;
      groupSelect.required = false;
      pinLabel.textContent = '教师口令';
      button.textContent = '进入教师版';
      note.textContent = '请输入教师专属口令。';
      switchRole.href = 'student.html';
      switchRole.textContent = '学生入口';
    } else {
      title.textContent = '选择小组 · 开始学习';
      groupLabel.hidden = false;
      groupSelect.hidden = false;
      groupSelect.required = true;
      groupSelect.innerHTML =
        '<option value="">请选择组号</option>' +
        Array.from({ length: 20 }, function (_, i) {
          return '<option value="' + (i + 1) + '">第' + (i + 1) + '组</option>';
        }).join('');
      pinLabel.textContent = '小组口令';
      button.textContent = '开始学习';
      note.textContent = '选择组号，输入教师发放的小组口令。';
      switchRole.href = 'teacher.html';
      switchRole.textContent = '教师入口';
    }

    form.onsubmit = async function (event) {
      event.preventDefault();
      if (button.disabled) return;
      button.disabled = true;
      message('正在连接云端并验证账号…');

      try {
        var group = role === 'student' ? Number(groupSelect.value) : 0;
        if (role === 'student' && (!Number.isInteger(group) || group < 1 || group > 20)) {
          throw new Error('请先选择第1—20组。');
        }

        var cfg = window.YULONG_CONFIG || {};
        if (!cfg.url || !cfg.publishableKey || !cfg.teacherEmail || !cfg.groupDomain) {
          throw new Error('云端配置不完整，请联系管理员。');
        }

        await loadSupabaseSdk();

        var client = window.supabase.createClient(cfg.url, cfg.publishableKey, {
          auth: {
            storage: window.sessionStorage,
            storageKey: 'yulong-auth-' + role,
            persistSession: true,
            autoRefreshToken: true,
            detectSessionInUrl: false
          }
        });

        var email = role === 'teacher'
          ? cfg.teacherEmail
          : 'group' + String(group).padStart(2, '0') + '@' + cfg.groupDomain;

        var authResult = await client.auth.signInWithPassword({
          email: email,
          password: pin.value
        });

        if (authResult.error) {
          throw new Error('账号或口令错误，或该账号尚未完成邮箱确认。请检查 Supabase Auth 用户设置。');
        }

        var rpcResult = await client.rpc('yulong_request', {
          p_role: role,
          p_action: 'login',
          p_data: role === 'student' ? { group: group } : {}
        });

        if (rpcResult.error) {
          await client.auth.signOut({ scope: 'local' });
          throw new Error('账号认证成功，但课堂权限验证失败：' + rpcResult.error.message);
        }

        message('登录成功，正在进入课堂…');
        location.reload();
      } catch (error) {
        message(error && error.message ? error.message : '登录失败，请检查网络和账号口令。');
      } finally {
        button.disabled = false;
      }
    };
  }

  window.addEventListener('error', function (event) {
    if (event && event.message) message('页面脚本异常：' + event.message);
  });

  if (document.readyState === 'complete') {
    setup();
  } else {
    window.addEventListener('load', setup, { once: true });
  }
})();
