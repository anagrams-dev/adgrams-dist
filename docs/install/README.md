# ADgrams の手順書 (クラウド管理者)

自社の Google Cloud に ADgrams を建てる手順。**上から順に、1 つずつ実行する。** 止まったら [困ったとき](troubleshooting.md) を見る。

> [!IMPORTANT]
> [2.2](#22-配布物を取って確かめる) のブロックは、**手順書のサイトの文書から写す** (サイトができるまでは、アナグラムから契約の書類などで受け取った 2 つのブロックを使う)。zip や配布用リポジトリの中のこの文書からは写さない (コマンドごと書き換えられると、見比べが効かない)。出たフィンガープリントを、毎回**契約の書類**と見比べる。メールやチャットで届いたものは使わない。

| 順 | すること | 待ち時間 |
|---|---|---|
| 1 | [事前の準備](#1-事前の準備) | 媒体アプリの審査 |
| 2 | [構築](#2-構築) | (独自ドメインのときだけ) DNS の反映 (数分〜数時間)・証明書 (最大 1 時間ほど) |
| 3 | [初期設定](#3-初期設定) | |
| 4 | [本番のセキュリティの点検](#4-本番のセキュリティの点検) | |
| 5 | [利用開始](#5-利用開始) | |

## 1. 事前の準備

### 1.1 値と、頼む人を決める

| 決めること | 例 | 注意 |
|---|---|---|
| ドメイン (任意) | `example.com` | 入れないと、画面と MCP は Cloud Run の run.app の URL で受ける (既定の形。NS・証明書の手順は要らない)。入れると、`adgrams.example.com` (画面) と `mcp.adgrams.example.com` (MCP) ができる (独自ドメインの形)。IP を絞る決まりがある・独自ドメインが要る・組織ポリシーで Cloud Run を外に出せない、のどれかのときだけ入れる。後から変えると URL が変わる ([形を後から変えるとき](custom-domain.md#形を後から変えるとき)) |
| リージョン | `asia-northeast1` | 東京 (`asia-northeast1`) か大阪 (`asia-northeast2`) だけ。**後から変えられない** |
| プロジェクト ID | `adgrams-prod-1234` | ADgrams だけを置く、新しいプロジェクト。**作るまで社外に出さない** |
| ADgrams を使う会社のドメイン | `example.com` | 運用者の Google アカウントのドメイン。社員なら誰でも画面の入口まで来られ、使えるのは ADgrams の管理者が `/admin/users` で足した人だけ ([3](#3-初期設定))。個人のドメイン (`gmail.com` など) は入れられない |
| MCP に届いてよい送り元 (任意。0〜5 個) | `160.79.104.0/21,153.61.208.0/20,203.0.113.10/32` | **ドメインを入れたときだけ**聞かれる。claude.ai の出口の 2 つ ([Anthropic の一覧](https://platform.claude.com/docs/en/api/ip-addresses)) と、会社の固定の IP。空にすると絞らない (既定の形は絞れない) |

途中で、次の人に頼む。先に声をかけておく。

| 頼む人 | 頼むこと | いつ |
|---|---|---|
| アナグラム | 配布用レジストリの読み取り ([1.2](#12-アナグラムに読み取りを頼む)) | いますぐ |
| 親のドメインの DNS を持つ人 | NS レコードの追加 ([2.6](custom-domain.md#26-ns-レコードを足す))。独自ドメインのときだけ | 構築の日 |
| 組織の管理者 | 組織ポリシーの例外 (事前チェックで止まったときだけ) | 構築の日 |
| Google Workspace の管理者 | OAuth クライアントを信頼済みにする ([4](#4-本番のセキュリティの点検)) | 構築の後 |
| claude.ai の組織のオーナー | コネクタの追加 ([5](#5-利用開始)) | 構築の後 |

### 1.2 アナグラムに読み取りを頼む

 - Cloud Shell で使うあなたのアカウントか、それが入ったグループのメールを、アナグラムに伝える
 - グループを勧める (更新を別の人がするときに、頼み直さずに済む)

### 1.3 媒体アプリを申請する

審査に時間がかかるので、すぐ始める。

| 媒体 | すること | リダイレクト URI |
|---|---|---|
| Google 広告 | developer token を申請する | ([2.4](#24-oauth-クライアントを作る) で作る) |
| Meta | Meta App を作る。運用者をテスターにして Standard Access で始める。「App Secret を要する」(Require App Secret) を有効にする | `<画面の URL>/connections/meta/callback` |
| Yahoo!広告 | API を申請する | `<画面の URL>/connections/yahoo/callback` |

`<画面の URL>` は、インストーラの最後の出力 (か `terraform output app_url`) の画面の URL。形で変わる。

 - 既定の形: `https://adgrams-frontend-<プロジェクト番号>.<リージョン>.run.app` (例 `https://adgrams-frontend-123456789012.asia-northeast1.run.app`)。番号は [2.3](#23-プロジェクトを作る) の後に `gcloud projects describe "${PROJECT_ID}" --format='value(projectNumber)'` で分かる
 - 独自ドメインの形: `https://adgrams.<ドメイン>` (例 `https://adgrams.example.com`)

## 2. 構築

### 2.1 Cloud Shell を開く

1. ADgrams 用のプロジェクトを作る人のアカウントで、[Cloud Shell](https://shell.cloud.google.com/) を開く。開いた後に `gcloud auth login` で別のアカウントに替えない
2. 次のブロックの `<…>` を自分の値に替えて、貼る

```bash
cat >~/adgrams.env <<'EOF'
PROJECT_ID=<ADgrams 用のプロジェクト ID>
VERSION=<入れる版。例 v0.1.0>
DIST_REPOSITORY=anagrams-dev/adgrams-dist
EOF
source ~/adgrams.env
```

 - 貼るのは Ctrl+V (Mac は ⌘+V)。貼ると、その場で実行される
 - Cloud Shell を開き直したら、まず `source ~/adgrams.env` を実行する

### 2.2 配布物を取って確かめる

**1. 取って、フィンガープリントを出す**

公開鍵は、下のブロックに入っている。前に置いた公開鍵 (`~/adgrams-bundles/release-signing-key.pub.pem`) があれば、それを使う。

```bash
mkdir -p ~/adgrams-bundles && cd ~/adgrams-bundles &&
  { [ -e release-signing-key.pub.pem ] || cat >release-signing-key.pub.pem <<'EOF'
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE8TuuCA0eUGi6/lB+mWa5xT7J/rgl
82+hC4If5R3NHVpCgZ87HJ/rqgzkWZqQk3cEVCakZUE4mh94xKDXtm23DA==
-----END PUBLIC KEY-----
EOF
  } &&
  curl -fsSLO "https://github.com/${DIST_REPOSITORY}/releases/download/${VERSION}/adgrams-${VERSION}.zip" &&
  curl -fsSLO "https://github.com/${DIST_REPOSITORY}/releases/download/${VERSION}/adgrams-${VERSION}.zip.sig" &&
  openssl pkey -pubin -in release-signing-key.pub.pem -noout &&
  openssl pkey -pubin -in release-signing-key.pub.pem -outform DER | openssl dgst -sha256
```

 - GitHub につながらないときは、アナグラムから zip と `.sig` をもらい、Cloud Shell の「アップロード」で上げて `~/adgrams-bundles` に移し、このブロックの `curl` の 2 行を消して貼る
 - アナグラムから鍵を替えたと契約の書類で知らされたときと、`Could not read` などが出てフィンガープリントが出ない (前の公開鍵のファイルが空か壊れている) ときは、前の公開鍵を消して (`rm ~/adgrams-bundles/release-signing-key.pub.pem`) から貼り直す
 - 「Open in Cloud Shell」のボタンや `git clone` では取らない

**2. フィンガープリントを見比べる**

 - **同じ**: 最後に出た行の `=` の後ろが、契約の書類のフィンガープリントと同じなら、次へ
 - **違う**: ここで止めて、アナグラムに知らせる

**3. 署名を確かめて、展開する**

```bash
cd ~/adgrams-bundles &&
  openssl dgst -sha256 -verify release-signing-key.pub.pem -signature adgrams-${VERSION}.zip.sig adgrams-${VERSION}.zip &&
  rm -rf adgrams-${VERSION} && unzip -q adgrams-${VERSION}.zip && cd adgrams-${VERSION}
```

 - **`Verified OK`**: 展開したフォルダ (`~/adgrams-bundles/adgrams-<版>`) に入っている。この後のコマンドは、すべてこのフォルダで実行する
 - **それ以外** (`Verification failure` など): 展開していない。zip を消して、アナグラムに知らせる
 - 同じ版をやり直すと、前に展開したフォルダは消える。[診断](troubleshooting.md#診断) のファイルがあれば、先に手元に落とす

### 2.3 プロジェクトを作る

組織 ID と請求先アカウントの ID を出す。

```bash
gcloud organizations list
gcloud billing accounts list
```

出た `ID` (組織) と `ACCOUNT_ID` (請求先) を、次のブロックに入れて貼る。

```bash
gcloud projects create "${PROJECT_ID}" --organization=<組織 ID> &&
  gcloud billing projects link "${PROJECT_ID}" --billing-account=<請求先アカウントの ID>
```

 - フォルダの下に作るときは、`--organization=<組織 ID>` を `--folder=<フォルダ ID>` に替える
 - 「already in use」と出たら、別の ID にする (`nano ~/adgrams.env` で直し、`source ~/adgrams.env`)
 - install を実行する人に、このプロジェクトの `roles/owner` が要る (作った人には付いている)
 - 作ったら、この後 [2.5](#25-1-回目の-install) まで続けて進める (間が空くと、ほかの人がインストーラのバケットの名前を先に取れる)

### 2.4 OAuth クライアントを作る

[Google Auth Platform](https://console.cloud.google.com/auth/overview) を開き、上でプロジェクトが ADgrams 用のものになっていることを確かめる。

1. 初めてなら、案内に沿ってアプリの名前とメールを入れる。対象 (Audience) は「内部」にする (運用者が組織の中の人のとき)
2. 「クライアント」で、次の 2 つ (Claude Code も使うなら 3 つ) を作る

| 作るもの | 種類 | 入れるもの | できた ID と secret |
|---|---|---|---|
| コネクタ用 (claude.ai) | ウェブ アプリケーション | 「Use this client for an AI-powered agent」を選ぶ (要確認)。リダイレクト URI は claude.ai のもの (要確認) | ID は [2.5](#25-1-回目の-install) で入れる。secret は claude.ai の組織のオーナーにだけ渡す |
| コネクタ用 (Claude Code、任意) | デスクトップ アプリ (要確認) | | ID は [2.5](#25-1-回目の-install) で入れる |
| 媒体連携用 (Google 広告・GTM・GA4・Drive) | ウェブ アプリケーション | リダイレクト URI `<画面の URL>/connections/google/callback` ([1.3](#13-媒体アプリを申請する) の `<画面の URL>`。install の最後の出力で分かってから足してもよい) | ID と secret は [3](#3-初期設定) で管理画面に入れる |

 - secret は、インストーラ・チャット・チケットに貼らない

### 2.5 1 回目の install

Cloud Shell を開き直したときは、先に [Cloud Shell が切れた](troubleshooting.md#cloud-shell-が切れた) のコマンドを貼る。

テストの環境なら、既定の形は、この install の `yes` の前に [テストの環境で建てるとき](troubleshooting.md#テストの環境で建てるとき) を行う (既定の形は、この 1 回で Firestore と KMS まで建てる)。

```bash
./installer/adgrams install --project="${PROJECT_ID}"
```

[1.1](#11-値と頼む人を決める) と [2.4](#24-oauth-クライアントを作る) の値を、聞かれた順に入れる。

| 聞かれること | 入れるもの |
|---|---|
| リージョン | 何も打たずに Enter で `asia-northeast1` |
| 顧客のドメイン (任意) | 既定の形 (run.app の URL) なら、何も打たずに Enter。独自ドメインの形なら `example.com` の形 |
| claude.ai のコネクタ用の OAuth クライアントの ID | `….apps.googleusercontent.com` |
| Claude Code のコネクタ用の OAuth クライアントの ID | 使わないなら、何も打たずに Enter |
| ADgrams を使う会社のドメイン | `example.com` の形。複数ならカンマで区切る。実行した人のアカウントのドメインなら、何も打たずに Enter。人やグループを直に入れるなら `user:`・`group:` で始める |
| MCP に届いてよい送り元の CIDR (ドメインを入れたときだけ) | カンマで区切る。絞らないなら、何も打たずに Enter |

 - **リージョンは、後から変えられない。** ドメインは後から変えられるが、URL が変わる ([形を後から変えるとき](custom-domain.md#形を後から変えるとき))。Enter の前に見直す
 - **既定の形 (ドメインを入れない)**: 1 回の install で終わる。NS も証明書の待ちも無い。変更の一覧と要約が出て、`yes` を求められる
   - 要約に「作り直すもの・消すもの」が**無い**: `yes` と打つ
   - **ある**: 打たずに止め、アナグラムに知らせる
   - 終わると画面の URL と MCP の URL が出る。[独自ドメインの形の手順](custom-domain.md) は飛ばして、すぐに [3](#3-初期設定) の 1 へ (最初の管理者を決める)
 - **独自ドメインの形**: NS レコードが出て止まる。**これは正常。** 出た NS を控えて、[2.6](custom-domain.md#26-ns-レコードを足す) へ
 - **止まったら**: 出た文を [インストーラが止まった](troubleshooting.md#インストーラが止まった) で探す。直して実行し直すと、また聞かれることがある

## 3. 初期設定

1. install が終わったら**すぐに**、画面の URL (インストーラの最後の出力。`terraform output app_url` でも分かる) を開き、オンボーディングで最初の ADgrams の管理者を決める。開いた人のメールが入っているので、管理者にする人のメール (1〜10 個) にして送る。開くのはクラウド管理者でなくてもよい (管理者にする人に URL を渡して、すぐ開いてもらう)。決めるまでは、社員の誰でも先に決められるので、間を空けない
2. ADgrams の管理者が、管理画面で媒体アプリの client id・client secret・developer token を入れる
3. ADgrams の管理者が、`/admin/users` で運用者のメールとロール (管理者・利用者) を入れて足し、画面の URL を伝える (ADgrams はメールを送らない)。足された人が画面を開くと、利用者になる
4. ADgrams の管理者が、運用者に案件とロールを割り当てる

 - 人を足す・止める・消すのは、ADgrams の管理者が `/admin/users` で行う。クラウド管理者が Cloud Shell で入力値を直す必要は無い
 - 足されていない社員は「ADgrams を使う許可がありません」で止まり、MCP も使えない
 - 管理者が全員いなくなったときと、オンボーディングで入れたメールを誤ったときは、クラウド管理者が Firestore を直して戻す ([ONBOARDING](../ONBOARDING.md#3-初期設定) の 5)

## 4. 本番のセキュリティの点検

使い始める前に、すべてに印を付ける。入力値は [入力値を直す](troubleshooting.md#入力値を直す) で直す。

 - [ ] `audit_bucket_locked` を `true` にした。**戻せない**ので、先に `audit_retention_days` (既定 400 日) を決める
 - [ ] `kms_protection_level` が `HSM` (既定) のまま
 - [ ] MCP の守りを確かめた。既定の形は、送り元を絞れない (Google のアクセストークンの確かめと 1 人ごとのレート制限で守る)。独自ドメインの形で送り元を絞るなら、`mcp_allowed_source_ranges` が空 (`[]`。絞らない) や `0.0.0.0/0` になっていない
 - [ ] `restrict_mcp_egress`・`restrict_api_egress` が `true` (既定) のまま。障害の切り分けで `false` にしたなら戻した (理由は [ONBOARDING](../ONBOARDING.md#4-本番のセキュリティの点検))
 - [ ] `binary_authorization_policy` を入れていない (今回は使わない)
 - [ ] オンボーディングで決めた管理者が、決めるはずの人だった (監査ログの `user.registered`・`user.invited` の `actor.via: onboarding`)。違えば、[3](#3-初期設定) の終わりのとおり戻す
 - [ ] `iap_accessors` が会社のドメイン (か、決めた人とグループ) だけ
 - [ ] `alert_notification_channels` (`projects/<p>/notificationChannels/<id>`) を入れた。入れないなら、理由を記録した
 - [ ] `cloud_run_max_instances` (既定 10) が、規模と費用の上限に合う
 - [ ] install・update を実行した人から、なりすましの権限を外した (下のコマンド)
 - [ ] コネクタ用と媒体連携用の OAuth の同意画面が「内部」 (運用者が組織の中の人のとき)
 - [ ] Google Workspace (か Cloud Identity) の管理コンソールの「API の制御」で、コネクタ用と媒体連携用のクライアントを信頼済みにした
 - [ ] Meta App の「App Secret を要する」が有効
 - [ ] コネクタの secret を claude.ai の組織のオーナーにだけ渡し、チャットやチケットに残していない
 - [ ] (任意) 管理画面のために `iap_reauth_max_age` (例 `"3600s"`) と `iap_access_levels` を入れた

なりすましの権限を見て、要らない人から外す。

```bash
gcloud iam service-accounts get-iam-policy "adgrams-deployer@${PROJECT_ID}.iam.gserviceaccount.com" --project="${PROJECT_ID}"
gcloud iam service-accounts remove-iam-policy-binding "adgrams-deployer@${PROJECT_ID}.iam.gserviceaccount.com" \
  --member="user:<外す人のメール>" --role=roles/iam.serviceAccountTokenCreator --condition=None --project="${PROJECT_ID}"
```

 - `adgrams-updater` も、`adgrams-deployer` を `adgrams-updater` に替えて同じようにする
 - 次に install・update を実行した人には、また付く

## 5. 利用開始

 - **claude.ai**: 組織のオーナーが、カスタムコネクタに MCP の URL を足し、コネクタ用 (claude.ai) のクライアントの ID と secret を入れる (要確認)。スコープは `openid email` だけにする (媒体のスコープを入れない)
 - **運用者**: ADgrams の画面を一度開いてから、claude.ai でコネクタの「接続」を押し、Google でログインする
 - **Claude Code**: 運用者が `claude mcp add --transport http` で同じ URL を足し、Claude Code 用のクライアント ID を渡す (形は要確認)
 - MCP の URL は、インストーラの最後の出力 (か `terraform output mcp_url`) から取る。形で変わる
   - 既定の形: `https://adgrams-mcp-<プロジェクト番号>.<リージョン>.run.app/mcp` (例 `https://adgrams-mcp-123456789012.asia-northeast1.run.app/mcp`)
   - 独自ドメインの形: `https://mcp.adgrams.<ドメイン>/mcp` (例 `https://mcp.adgrams.example.com/mcp`)
 - MCP の URL とクライアント ID は、ADgrams のホームにも出る

## 更新

アナグラムから新しい版を知らされたら行う。

1. `nano ~/adgrams.env` で `VERSION` を新しい版にして、`source ~/adgrams.env`
2. [2.2](#22-配布物を取って確かめる) を同じように行う (前に置いた公開鍵を使う。フィンガープリントも毎回見比べる)
3. 新しい版のフォルダで実行する

```bash
./installer/adgrams update --project="${PROJECT_ID}"
```

 - 要約に「作り直すもの・消すもの」があれば、消えてよいかを確かめてから `yes` と打つ
 - 版を打つよう求められたら、入れる版 (例 `v0.1.0`) を打つ
 - 実行する人に要るもの: このプロジェクトの `roles/owner` と、配布用レジストリの読み取り ([1.2](#12-アナグラムに読み取りを頼む))
 - **止まったら**: 上のエラーを直し、**同じ版のフォルダで**同じコマンドを実行し直す

### 前の版に戻す

1. 戻す先の版で [2.2](#22-配布物を取って確かめる) を行う
2. そのフォルダで `./installer/adgrams update --project="${PROJECT_ID}"` を実行し、求められたら戻す先の版を打つ
3. 要約 (とくに作り直す・消すもの) を見てから `yes` と打つ

 - install では戻せない
 - Cloud Run のコンソールでリビジョンを戻さない (3 つのサービスの版がずれる)

## アンインストール

テストの後や解約のときに、プロジェクトごと消す。

```bash
./installer/adgrams uninstall --project="${PROJECT_ID}"
```

1. 消すプロジェクトの ID を、もう一度打つ
2. gcloud の確認 (Y/n) に `Y` と答える

 - プロジェクトの中のすべて (Firestore のデータ・媒体連携のトークン・鍵・バケット・Cloud Run など) が消える
 - 30 日ほどは `gcloud projects undelete "${PROJECT_ID}"` で戻せる。同じプロジェクト ID は、もう使えない
 - 監査ログのバケットをロックしていたときは、保持の期間が過ぎるまでバケットが残ることがある (要確認)

プロジェクトの外に残るものを、手で戻す (1〜5 のうち当てはまるものは、インストーラも一覧を出す。1 は独自ドメインのときだけ)。

1. (独自ドメインのときだけ) 親の DNS に足した、`adgrams.<ドメイン>` の NS レコード
2. Google の OAuth クライアント (このプロジェクトの外で作ったものだけ)
3. claude.ai のコネクタと、Claude Code に足した MCP の設定
4. 配布用レジストリの読み取り (アナグラムに外してもらう)
5. Cloud Shell の `~/.adgrams/tfdata/<プロジェクト ID>`
6. 媒体アプリ (Meta App・Yahoo のアプリ・developer token)。要らなければ、媒体の画面で消す
7. Cloud Shell の手元のファイル (ほかのプロジェクトに使っていなければ): `rm -rf ~/.adgrams ~/adgrams-bundles ~/adgrams-inputs.json ~/adgrams.env`

## ほかの文書

 - [困ったとき](troubleshooting.md): インストーラが止まった・Cloud Shell が切れた・入力値を直す・組織ポリシー・テストの環境・診断
 - [独自ドメインの形の手順](custom-domain.md): NS レコード・2 回目の install・形を後から変えるとき・送り元を絞ったときの 403
 - [信頼のしくみ](trust.md): 署名を確かめる理由と、インストーラが確かめるもの
 - [インストーラがすること](installer.md)
 - [要確認](unverified.md): 本物の環境で、まだ確かめていないこと
