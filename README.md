# 鱼龙共舞 · 点亮希望 | 云端课堂部署

本版本为单课堂、1位教师、20组学生。保留原始互动页面和统计导出；创意造灯仍为本地互动，不上传设计图。需完成以下配置才可以上线。

## 1. Supabase（https://supabase.com/dashboard）
1. 建立新的项目；选择学校网络实测可达的区域，设置独立数据库密码。
2. SQL Editor → New query，粘贴 `supabase/schema.sql` 全文执行（仅执行一次，事务失败时先查看报错）。
3. Authentication → Users → Add user，创建 `teacher@yulong.example.com` 与 `group01@yulong.example.com` 至 `group20@yulong.example.com` 共21个账号。每个设置独立高强度随机密码，开启 Auto Confirm User。示例域名仅作为登录标识，不用于发送邮件；如平台拒绝该域名，改用自己管理的域名，同时修改绑定SQL与配置文件。
4. Authentication 的用户注册设置中关闭公开注册；保留 email/password 登录。不要将口令发送到公共仓库。
5. SQL Editor 执行 `supabase/bind_accounts.sql`，确认全部21个账号绑定成功（0为教师）。
6. 从项目 Connect/API Keys 获取 Project URL 和 publishable key（或 legacy anon key）。修改 `docs/config.js` 的 url 与 publishableKey。**禁止填写 secret key、service_role key 或数据库密码。**
7. 公开网站仅包含 `docs/`，不得将账号密码表放到仓库。数据库默认只允许成员读取同步信号，所有进度与成员映射在私有 schema，RPC 根据 auth.uid() 校验角色及组号。

## 2. GitHub Pages
将本包根目录的 `docs/`、`supabase/`、README.md、.gitignore 上传到 https://github.com/tju-dhj/yulong-classroom（不要再套一层文件夹）。Settings → Pages → Deploy from a branch → main → /docs → Save。查看 Actions 部署结果。

预期地址：
- https://tju-dhj.github.io/yulong-classroom/
- https://tju-dhj.github.io/yulong-classroom/teacher.html
- https://tju-dhj.github.io/yulong-classroom/student.html

## 3. 验收（必须在真实云端完成）
- 教师和至少两组学生使用独立设备或浏览器会话登录，初始状态等待开课。
- 教师逐关推进，学生不允许自行跳关；Realtime 推送更新，3秒轮询兜底（延迟取决于网络）。
- 第二关点击正确/错误区域，第三关分类正确/错误，检查教师统计和 CSV。
- 用学生 JWT 调用 teacher advance/reset 或访问其他组数据，必须拒绝；未授权账号不得读取 signal。
- 刷新同一标签页恢复会话与进度，关闭标签后重新登录同组恢复进度。断网重连检查状态；断网期间不支持离线提交。在线定义为15秒内有心跳，后台标签可能被浏览器限流。
- 用20个独立组账号并发验证，检查学校网络能访问 github.io、supabase.co 和 jsdelivr CDN；无法访问则不要直接用于正式上课。
- 导出 CSV 后再重置，重置会清空本次答题记录并回到等待状态；旧关卡提交会被 epoch/stage 校验拒绝。

## 4. 范围与限制
- 页面公开，身份认证只保护云端课堂操作和记录，静态教学内容及客户端内的答案不能保密；适合教学互动，不适合高风险考试。
- 同组多个设备共享答题记录；不同组账号隔离。仅支持单课堂，不支持多班并行。
- 当前依赖 jsDelivr 上的 Supabase JS v2 CDN；正式使用前请测试学校网络、考虑固定并自托管经验证的 SDK 版本。
- 前端 JavaScript 已用 node --check 检查；尚未在实际 Supabase 项目执行 SQL 或完成浏览器并发联调。未实际发布。
