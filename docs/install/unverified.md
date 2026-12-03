# 要確認

本物の Google Cloud で、まだ確かめていないこと。導入と更新のときに、当たる項目があれば気をつける。確かめたら、アナグラムに知らせる。

 - Artifact Registry が OCI の referrers API に応じるか。応じないと署名は `sha256-<hex>` の tag に置かれ、tag の上書きの禁止 (immutable tags) と、やり直しのときにぶつからないか (1 回目の複製は通った。やり直しは見ていない)
 - 組織ポリシーの `--effective` の答えの形 (`spec.rules`)
 - Cloud Run の `describe` の答えの形を、update の途中の失敗の報告と diagnose が読めるか (サービスが無いときの文と、install・update の版の確かめは通った)
 - ロックした監査ログのバケットがあるとき、プロジェクトの削除がどうなるか
 - Claude Code のコネクタのクライアント (デスクトップ アプリの種類か) と、`claude mcp add` のコマンドの形
 - 新しい版で provider が上がった後に、前の版の配布物で戻せるか (前の版の Terraform が state を読めずに止まるかもしれない)
 - `asia-northeast2` (大阪) で、使う機能 (FQDN ルール・HSM の鍵など) がすべて使えるか
 - apply の途中で Cloud Shell が切れて残った state のロックを、[state のロックを外す](troubleshooting.md#state-のロックを外す) の `force-unlock` で、本物の Cloud Storage の backend から外せるか
 - `adgrams-deployer` に要るロール (本物の plan から並べ、`roles/owner` から絞る)
 - Cloud Shell で IPv6 を止めた後も、Terraform (Go) が Logging API に IPv6 のアドレスでつなごうとして `connect: cannot assign requested address` で失敗することがある (v0.2.0 の install で 2 回。実行し直して通った。`curl -4` と `dig` は通り、原因は分かっていない)
 - 管理者がいなくなったときに Firestore を直して戻す手順 ([管理者がいなくなったとき](troubleshooting.md#管理者がいなくなったとき)) の細部
 - 独自ドメインの形で、証明書 (ロードバランサの認証) が、A レコードを足してから発行されるまでの時間。MCP の Cloud Armor (path の絞り込み・送り元の許可)・Frontend の IAP・80 番の HTTPS への転送の後ろでも発行されるか (されなければ、証明書を DNS 認証に戻し、顧客の DNS に CNAME も足すことになる)
 - 顧客の DNS に勧める CAA の発行元 (`pki.goog`・`letsencrypt.org`) で、Google が管理する証明書が発行されるか
 - Yahoo!広告 (YDA・YSS) の、広告アカウントの利用者の権限の区分と名前。読み取りだけの権限があり、その人のトークンでは API の書き込みが断られるか ([ロールと媒体の権限](roles.md#媒体側の権限の勧め方))
 - 媒体側で読み取り専用の人が、ADgrams の連携を通せるか (ADgrams は読むだけの人にも、Meta の `ads_management`・GA4 の `analytics.edit`・GTM の `tagmanager.publish` など、書き込みのスコープを求める)
 - GTM のコンテナの「承認」の人が、API でバージョンを作れ、公開は断られるか。「編集」の人は API でもバージョンを作れないか
