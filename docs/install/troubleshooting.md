# 困ったとき

[手順書](README.md) の途中で止まったときに見る。

## インストーラが止まった

出た文を下の表で探し、直してから**同じ版で** (最初に出た `ADgrams <版> を使います` の版を `--version=<その版>` で付けて) 実行し直す。何度実行しても同じ結果になる。

| 出た文 | すること |
|---|---|
| 事前チェックで、直すものが … つ見つかりました | 並んだものをすべて直す |
| domain は使いません (事前チェックか「入力値の形が違います」の上に出る) | 前の版の入力値。[入力値を直す](#入力値を直す) で `"domain"` を消し、`"app_domain"` に、画面のドメイン (前の `domain` が `example.com` なら `adgrams.example.com`) を入れる。`"domain": null` だけなら止まらない |
| app_domain に、IAP を通す会社のドメイン … と同じ値が入っています | 会社のドメインそのものは使えない。`adgrams.<会社のドメイン>` のようなサブドメインか、ADgrams のために取ったドメインにする (保存した入力値なら [入力値を直す](#入力値を直す) で直す。問いに答えて止まったなら、install を実行し直して答え直す) |
| … の権限がありません | 実行する人に、このプロジェクトの `roles/owner` を付ける (グループからでもよい) |
| 課金が有効ではありません | コンソールの [お支払い](https://console.cloud.google.com/billing/linkedaccount) で、プロジェクトに請求先アカウントをつなぐ |
| 組織ポリシー … | 組織の管理者に [組織ポリシー](#組織ポリシー) の表を見せ、このプロジェクトの例外を頼む |
| バケット … は、プロジェクト … のものではありません | 同じ名前のバケットを、ほかの人が先に作っている。別のプロジェクト ID で [2.0](README.md#20-プロジェクトを作る) からやり直す |
| バケット … の持ち主を確かめられません | 上に出た gcloud のエラー (権限・ネットワーク) を直す |
| … の A レコードを問い合わせられませんでした (dig が失敗しました。独自ドメインのときだけ) | Cloud Shell から `8.8.8.8` に DNS で届くかを確かめる |
| Terraform の出力 lb_ip_address (ALB の IP) を読めません | 1 回目の install の ALB の IP の apply が通ったかを、上に出た Terraform のエラーで確かめ、実行し直す |
| adgrams-deployer になりすませません | 権限の反映を待っている。数分待つ |
| 配布用のレジストリから … のイメージを読めません | アナグラムに読み取りを頼む ([1.2](README.md#12-アナグラムに読み取りを頼む)) |
| … のイメージの署名を、配布物の公開鍵で確かめられません | 続けない。[診断](#診断) のファイルを付けて、アナグラムに知らせる |
| IPv6 で Google の API (logging.googleapis.com) につながらず、インストーラが IPv6 を止められませんでした | インストーラは Cloud Shell では IPv6 を自分で止めて進む。Cloud Shell の外で実行したときと、`sudo` が無い・パスワードを求める・設定が効かないとき、[診断](#診断) (手元を変えないので止めない) では止まる。`sudo sysctl -w net.ipv6.conf.all.disable_ipv6=1 net.ipv6.conf.default.disable_ipv6=1` を実行してから、実行し直す |
| Google の API (logging.googleapis.com) に、IPv4 でも IPv6 でもつながりません | Cloud Shell のネットワークを確かめる。Cloud Shell を開き直してから ([Cloud Shell が切れた](#cloud-shell-が切れた))、実行し直す |
| plan を作れません・apply が失敗しました | 上に出た Terraform のエラーを直す |
| 証明書が効きません (独自ドメインのときだけ) | `dig @8.8.8.8 +short A <ADgrams のドメイン>` (`mcp.` の名前も。ALB の IP だけを指すか) と、`dig @8.8.8.8 +short AAAA <ADgrams のドメイン>` (`mcp.` の名前も。AAAA が無いか) と、CAA (親のドメインの CAA が発行元 `pki.goog`・`letsencrypt.org` を許しているか) と、`gcloud certificate-manager certificates list` の状態を見る |
| この配布物の版 (…) は、…に入れた版 (…) より古いので、install しません | 最後に install・update した版を `--version=<版>` で付けて実行し直す。戻すなら [前の版に戻す](README.md#前の版に戻す) |
| この配布物の版 (…) は、…に入れた版 (…) より新しいので、install しません | 版を上げるのは [更新](README.md#更新) の update。版を上げずに install し直すなら、入れた版を `--version=<版>` で付ける |
| 入れた版の記録 (…) が無いのに、adgrams-… が、この配布物 (…) とは別のイメージ (…) で動いています | 出た文の update のコマンドを実行し、求められた版を打つ |
| Cloud Run のサービス adgrams-… があるかを確かめられません・Cloud Run の API が有効かを確かめられません | 上に出た gcloud のエラー (権限・ネットワーク) を直す |
| 入れた版の記録 (…) の版 (…) を読めません | 続けない。[診断](#診断) のファイルを付けて、アナグラムに知らせる |
| Error acquiring the state lock | [state のロックを外す](#state-のロックを外す) |
| Terraform の出力 … を読めません | `terraform output` が空か、https の URL でない。plan・apply が最後まで通ったかを確かめ、上に出た Terraform のエラーを直してから実行し直す |
| 動作確認が通りません (「送り元を絞っていない形では返らない答えです」を含む) | 既定の形と、送り元を絞っていない独自ドメインの形では、PRM と MCP が HTTP 403 を返さない。403 は Cloud Run の ingress や組織ポリシーなど、ADgrams の外の止め方が疑わしいので、[組織ポリシー](#組織ポリシー) と Cloud Run のログを見る。直したら実行し直す |
| Terraform のフォルダに、Terraform が自動で読む入力値のファイルがあります | 配布物の `infrastructure/terraform` に置いた `terraform.tfvars` などを消す |
| 置いた公開鍵 (…) が、このランチャの公開鍵と違うか、読めません | 鍵を替えたと契約の書類で知らされたときだけ、`rm ~/adgrams-bundles/release-signing-key.pub.pem` で消し、新しいブロック ([2.2](README.md#22-adgrams-コマンドをインストール)) を貼ってから実行し直す。それ以外は続けず、アナグラムに知らせる |
| … の署名を確かめられません。展開しません | 続けない。zip と `.sig` を消して、アナグラムに知らせる |
| 配布用リポジトリの最新の版を読めません・… の配布物を取れません | 通信と版を確かめる。GitHub につながらないときは、アナグラムから受け取った zip と `.sig` を `~/adgrams-bundles` に置き、`--version=<版>` を付けて実行する |
| adgrams: command not found・No such file or directory (`~/bin/adgrams`) | [2.2](README.md#22-adgrams-コマンドをインストール) のブロックを貼り直す |

## Cloud Shell が切れた

[2.1](README.md#21-cloud-shell-を開く) のとおりに Cloud Shell を開き直し、止まったコマンドを実行し直す。途中で新しい版が出ていることがあるので、止まったときの版を `--version=<版>` で付ける (update の途中なら新しい版)。

## state のロックを外す

`Error acquiring the state lock` で止まったときに行う。

1. ほかの人が、いま install・update を実行していないことを確かめる (動いている実行のロックを外すと、state が壊れる)。下のコマンドは最初にプロジェクトを出すので、止まった実行のプロジェクトか確かめる
2. エラーの `Lock Info:` の `ID:` の値を控える
3. 止まった実行をした人とは別の人が外すときは、先に、自分が `adgrams-deployer` になりすませるようにする。反映に数分かかることがあるので、4 で権限が無いと出たら、数分待って貼り直す

```bash
p="$(gcloud config get-value project)" && [ -n "${p}" ] && echo "プロジェクト: ${p}" &&
  gcloud iam service-accounts add-iam-policy-binding "adgrams-deployer@${p}.iam.gserviceaccount.com" \
    --member="user:$(gcloud config get-value account)" --role=roles/iam.serviceAccountTokenCreator --condition=None --project="${p}"
```

4. `<最後に install・update した版>` と `<ロックの ID>` を替えて貼る

```bash
(PROJECT_ID="$(gcloud config get-value project)" && [ -n "${PROJECT_ID}" ] && echo "プロジェクト: ${PROJECT_ID}" &&
  cd ~/adgrams-bundles/adgrams-<最後に install・update した版> &&
  source installer/versions.env &&
  TF_DATA_DIR=~/.adgrams/tfdata/"${PROJECT_ID}" \
    GOOGLE_IMPERSONATE_SERVICE_ACCOUNT="adgrams-deployer@${PROJECT_ID}.iam.gserviceaccount.com" \
    ~/.adgrams/bin/terraform-"${TERRAFORM_VERSION}"/terraform -chdir=infrastructure/terraform force-unlock <ロックの ID>)
```

5. 確かめを求められたら `yes` と打つ。外れたら、止まったコマンドを実行し直す (最後まで進むと、3 で付けた権限も外れる)。実行し直さないなら、3 で付けた権限を外す

```bash
p="$(gcloud config get-value project)" && [ -n "${p}" ] &&
  gcloud iam service-accounts remove-iam-policy-binding "adgrams-deployer@${p}.iam.gserviceaccount.com" \
    --member="user:$(gcloud config get-value account)" --role=roles/iam.serviceAccountTokenCreator --condition=None --project="${p}"
```

## 入力値を直す

入力値の正は、入力値のバケットの `terraform.tfvars.json`。取ってきて直し、戻してから install を実行し直す。

1. 取ってくる。出たプロジェクトが直したい ADgrams のものか確かめる (違えば、[2.1](README.md#21-cloud-shell-を開く) のとおりプロジェクトを選んで Cloud Shell を開き直す)

```bash
p="$(gcloud config get-value project)" && [ -n "${p}" ] && echo "プロジェクト: ${p}" &&
  rm -f ~/adgrams-inputs.json &&
  gcloud storage cp "gs://${p}-adgrams-inputs/terraform.tfvars.json" ~/adgrams-inputs.json
```

2. 直す (保存は Ctrl+O → Enter、閉じるのは Ctrl+X)

```bash
nano ~/adgrams-inputs.json
```

3. `<最後に install・update を終えた版>` を替えて貼り、戻して install を実行し直す (update が途中で止まったままなら、前の版。先に update を終えてもよい)

```bash
p="$(jq -r '.project_id // empty' ~/adgrams-inputs.json)" && [ -n "${p}" ] &&
  gcloud storage cp ~/adgrams-inputs.json "gs://${p}-adgrams-inputs/terraform.tfvars.json" &&
  ~/bin/adgrams install --project="${p}" --version=<最後に install・update を終えた版>
```

 - 変更の一覧が出たら、確かめてから `yes` と打つ
 - 名前と形は `infrastructure/terraform/variables.tf`。例は [test.tfvars.json](../../infrastructure/terraform/examples/test.tfvars.json) と [production.tfvars.json](../../infrastructure/terraform/examples/production.tfvars.json)
 - `images` は書かない (インストーラが作る)
 - 前の版の入力値に `"domain": null` が残っていると、plan に `Value for undeclared variable` の警告が出る。止まらないので、そのままでよい (消してもよい)
 - 前の値も残っている (`gcloud storage ls --all-versions "gs://$(jq -r .project_id ~/adgrams-inputs.json)-adgrams-inputs/"`)

### 後から変えられないもの

`app_domain` は、この表に無い。形を変える手順は [形を後から変えるとき](#形を後から変えるとき)。

変えると、事前チェック・plan・apply のどこかで止まる (plan では「Instance cannot be destroyed」と出る)。誤ったまま作ったら、プロジェクトを削除して、別のプロジェクト ID で建て直すしかない。

| 入力値 | いつから変えられないか |
|---|---|
| `project_id` | はじめから |
| `region` | 1 回目の install の後 |
| `firestore_location`・`firestore_cmek`・`kms_protection_level` | 独自ドメインの形: 2 回目の install の後 (その前なら直せる)。既定の形: 1 回目の install で `yes` を打った後 (その前なら直せる) |
| `audit_bucket_locked` | `true` にした後 |

## 形を後から変えるとき

[入力値を直す](#入力値を直す) で `app_domain` を変え、`install` を実行する。

 - 既定から独自ドメインへ・別のドメインへ: A レコードのところで止まるので、出たとおりに DNS に足して、もう一度 `install` を実行する。別のドメインへ替えたときは、前の名前の A レコードを消す
 - 独自ドメインから既定へ: `app_domain` を `null` にし (`mcp_allowed_source_ranges` を入れていたら `[]` にする)、`install` を実行する。その後、DNS の A レコード 2 つを消す (残すと、手放した IP を得た人がこの名前を名乗れる)
 - 要約に「消す:」「作り直す:」の行が出てよい。名前がすべて `module.lb[0].` で始まるなら `yes` と打つ。既定から独自ドメインへのときだけは、`module.cloud_run.google_cloud_run_v2_service_iam_member.frontend_iap_invoker`・`module.cloud_run.google_iap_web_cloud_run_service_iam_member.accessors`・`module.cloud_run.google_iap_settings.frontend` で始まるものも消えてよい (ALB の IAP に替わる)。ほかの名前が出たら、打たずにアナグラムに知らせる
 - URL が変わるので、媒体アプリ (Google・Meta・Yahoo) の redirect URI と、claude.ai・Claude Code のコネクタの MCP の URL を、新しい URL で登録し直す

## 管理者がいなくなったとき

ADgrams の管理者が全員いなくなった (辞めた・止まった) とき、またはオンボーディングで入れたメールが誤っていて誰も管理者として入れないときは、クラウド管理者が Firestore を直して戻す。先に Firestore のデータアクセスの監査ログを有効にして、誰が直したかを残す。

 - 管理者にしたい人が利用者にいれば、`users/{sub}` の `is_admin` を `true` にする
 - 利用者がまだ 1 人もいなければ、`user_invitations` と `system/onboarding` を消す。次に画面を開いた人に、オンボーディングがまた出る

## 暗号文が壊れたとき

KMS で開けない暗号文 (KMS の鍵の名前を誤って替えた・文書を別の文書から写した) や、形の壊れた文書があると、ADgrams はトークンや secret を使わずに止まる。

| 文書 | 起きること | 直し方 |
|---|---|---|
| 媒体連携 (`media_connections/{sub}:{token_set}`) | 交換は `RELINK_REQUIRED` になり、API は ERROR のログを残す。本人の解除と管理者の停止では、文書を捨てる (`unlinked`・`decryption_failed` の記録が残る) | 運用者が媒体連携の画面でつなぎ直す (文書が作り直される)。Firestore を直す必要は無い |
| 媒体アプリの secret を開けない (形は正しい) | その媒体アプリを使う交換・連携は `MEDIA_UNAVAILABLE` になり、API は「管理者が媒体アプリを確かめて登録し直す」ERROR のログを残す | ADgrams の管理者が、管理画面で `client_secret` (Google 広告は developer token も) を入れ直す。`client_id` を変えなければ、運用者の連携はそのまま使える |
| 媒体アプリの文書の形が壊れた (暗号文の形が違う・`provider` が path と違う) | 管理画面の `GET /admin/media-apps` と `PUT /admin/media-apps/{provider}` が 500 になる (画面から直せない) | クラウド管理者が Firestore の `media_apps/{provider}` を消し (Firestore のデータアクセスの監査ログに残る)、ADgrams の管理者が管理画面で登録し直す。`client_id` を前と同じにすれば、運用者の連携はそのまま使える |

 - `KMS_KEY_MEDIA_TOKENS` を誤って別の鍵に向けると、全員の媒体連携が次の交換で `relink_required` (`decryption_failed`) になる。鍵の名前は Terraform の出力から入れ、手で替えない
 - Firestore を直接書き換えるのは、上の表と[管理者がいなくなったとき](#管理者がいなくなったとき)・[一般に許す一覧の文書が壊れたとき](#一般に許す一覧の文書が壊れたとき)の「文書を消す」「`is_admin` を直す」ときだけにする。暗号文を手で写したり作ったりしない (暗号文は文書の path に結び付いているので、別の文書では開けない)

## 一般に許す一覧の文書が壊れたとき

Firestore の一般に許す一覧の文書 (`general_write_lists/{媒体}`。媒体は `google_ads`・`meta`・`yda`・`yss`・`ga4`) の形が壊れる (手で書き換えた・別の文書から写した) と、ADgrams はその媒体の一覧を読めない。壊れた文書は書き換えずに残る。

| 場面 | 起きること |
|---|---|
| 運用者の書き込み (Claude から) | その媒体の一覧を空とみなす。一般の、配信中のキャンペーンの中の物とアカウント全体に効く物への書き込みは `[ROLE_DENIED]` (一般に許す一覧を読めなかった) で断る。責任者の書き込みと、読み取りは通る |
| `ad_guide` | その媒体の「一般に許す一覧」の節に、読めなかったことが出る |
| 管理画面 | 「管理 → 一般に許す一覧」は、どの媒体も出ず「一般に許す一覧を取得できませんでした」になる。画面から足す・外すこともできない |
| ログと監査ログ | API (Cloud Run の `adgrams-api`) は、その媒体を呼ぶたびに「`<媒体>` の一般に許す一覧を思わぬ例外で読めない・作れないので、交換の答えから省きます: GeneralWriteListUnreadable …」の ERROR のログを残す。監査ログでは、`api.token_exchange` の `exchange.general_writes_unavailable` と、書き込みの `mcp.tool_call` の後の記録の `decision.delivery.general_writes_unavailable` が true になる |

 - Firestore に一時的に届かないときも、同じように一般の書き込みを断る (ログは WARNING)。届けば戻るので、直すことは無い

直し方:

1. API の ERROR のログで、壊れた媒体を見る
2. クラウド管理者が、先に Firestore のデータアクセスの監査ログを有効にしてから、Firestore のコンソールで `general_write_lists/<媒体>` を開き、`rows` の行 (`collection`・`kind`・`reason`) を読めるだけ控えてから、文書を消す
3. 次にその媒体を呼んだとき (か、ADgrams の管理者がその媒体の行を足す・外したとき) に、今の版の勧める行で一覧が作り直される。消した直後から、画面は出るようになる
4. ADgrams の管理者が「管理 → 一般に許す一覧」で、控えた行と見比べ、足していた行を足し直し、外していた勧める行を外す。前に足し外しした行は、監査ログの `general_write.added`・`general_write.removed` の記録でも分かる ([アラートごとの意味と対応](#アラートごとの意味と対応))

## アラートごとの意味と対応

監査のアラート (Cloud Monitoring。`alert_notification_channels` を入れたときだけ作られる) が届いたら、アラート名で下の表を見る。記録は監査ログバケット `adgrams-audit` にあり、ADgrams の管理画面の監査ログ (一覧と CSV) でも見られる (`adgrams-audit-config-changes` だけは、Cloud Logging の管理アクティビティの監査ログ (`_Required`) にある)。

| アラート | 意味 | すること |
|---|---|---|
| `adgrams-audit-config-changes` | 監査の守り (ログのシンク・除外・バケット・ビュー・リンク、KMS の IAM・鍵の版) を変える操作があった | Cloud Logging の管理アクティビティの監査ログで、誰が何を変えたかを見る。心当たりが無ければ、変更を戻し、その人の権限を見直す |
| `adgrams-admin-self-membership` | ADgrams の管理者が、自分を案件に足した・自分のロールを変えた・自分に管理者の印を付けた | 管理画面の監査ログで、`api.admin_change` の `change.self` が true の記録の人と案件を見る。本人に理由を確かめ、不要なら外す |
| `adgrams-admin-granted` | 管理者になりうる変更があった (管理者の印・管理者の招待・管理者の招待からの登録。オンボーディングを含む) | 監査ログで `change.changes.is_admin.to` が true の記録の、足した人と足された人を見る。心当たりが無ければ、足された人の管理者の印を外し、招待を取り消す |
| `adgrams-general-write-added` | ADgrams の管理者が、一般に許す一覧に行を足した (「まだ採っていない勧め」を採ったときも)。一般の運用者が、どの案件でも、その媒体の配信中のキャンペーンの中の物とアカウント全体に効く物に、その変更をできるようになった | 管理画面の「管理 → 監査ログ」で、記録の種類を `api.admin_change` (と媒体) に絞り、対象が `general_write.added general_write:<媒体>:<コレクション>:<種類>` の記録を見る。足した人は「本人」、行は「詳細」の `change.changes` の `collection`・`kind`・`reason` (それぞれ `to`) で、勧める行を採ったときは `recommended` の `to` が true。意図した変更なら対応は要らない。意図しないなら、ADgrams の管理者が「管理 → 一般に許す一覧」で、その行の「外す」を押す (監査ログに `general_write.removed` が残る)。足した人に心当たりが無ければ、その人の管理者の印も見直す |
| `adgrams-audit-gaps-high` | 監査の欠落の検知で「高」が見つかった (MCP の実行の前後の記録と、API の交換の記録が合わない) | 管理画面の監査ログの欠落の検知で、見つかった呼び出しを見る。記録が消された・書けなかった疑いがあるので、監査ログバケットのシンクと権限を確かめ、解決しなければ[診断](#診断)のファイルを付けて、アナグラムに知らせる |

## 組織ポリシー

インストーラの事前チェックが次を調べる (読むために、このプロジェクトの `orgpolicy.googleapis.com` を有効にする)。引っかかったら、組織の管理者に、このプロジェクトの例外を頼む。

| 制約 | 要ること |
|---|---|
| `run.managed.requireInvokerIam` | 効いていないこと (ADgrams は Cloud Run の呼び出しの IAM を外す。既定の形では MCP を run.app で公開し、独自ドメインの形では LB の後ろに置く) |
| `run.allowedIngress` | 既定の形: `internal` と `all`。独自ドメイン: `internal` と `internal-and-cloud-load-balancing`。既定の形で `all` が許されていなければ、入力値に独自ドメイン (`app_domain`) を入れて ALB の形で建てる |
| `run.allowedVPCEgress` | `all-traffic` が許されていること |
| `run.allowedBinaryAuthorizationPolicies` | Binary Authorization のポリシーを付けないサービスが許されていること |
| `gcp.resourceLocations` | リージョン (と Firestore の場所) が許されていること |
| `gcp.restrictNonCmekServices` | Cloud Storage・Cloud Logging・Artifact Registry・Cloud Run・Firestore に CMEK を求めないこと (Firestore は、入力値の `firestore_cmek` を `true` にすれば CMEK にできる) |
| `compute.restrictLoadBalancerCreationForTypes` | 独自ドメインの形のとき、`GLOBAL_EXTERNAL_MANAGED_HTTP_HTTPS` が許されていること |
| `iam.allowedPolicyMemberDomains` | 注意だけを出す。会社のドメイン (`iap_accessors`) が、許されたドメインのものであること |

## テストの環境で建てるとき

 - [2.4](README.md#24-install-する) の変更の一覧が出た後 (独自ドメインの形は 2 回目の install で)、`yes` を打たずに止めて、[入力値を直す](#入力値を直す) で `"kms_protection_level": "SOFTWARE"` と `"deletion_protection": false` を足す ([test.tfvars.json](../../infrastructure/terraform/examples/test.tfvars.json) と同じ)。足したら install を実行し直す (入力値はもう保存されている)。`yes` を打つと HSM と削除保護で建ち、`kms_protection_level` は後から変えられない
 - `audit_bucket_locked` は `false` (既定) のままにする
 - 本物の広告アカウントを使うなら、テストでも独自ドメインの形にして `mcp_allowed_source_ranges` を絞る (既定の形は絞れない)
 - 終わったら、プロジェクトを削除する

## 診断

アナグラムに問い合わせるときに付けるファイルを作る。クラウドのものは何も変えない。

```bash
~/bin/adgrams diagnose --version=<最後に install・update した版>
```

 - 版を付けると、`~/adgrams-bundles` に置いた zip を使う (GitHub につながらなくても動く)

 - 今のフォルダに `adgrams-diagnose-<時刻>.txt` ができる。Cloud Shell の「ダウンロード」で手元に落とし、アナグラムに送る
 - トークンや秘密鍵の形の値は消してあるが、ログの中のメールなどは残る。送る前に中を読む
