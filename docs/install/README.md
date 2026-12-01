# ADgrams の手順書 (クラウド管理者)

自社の Google Cloud に ADgrams を建てる手順。**上から順に、1 つずつ実行する。** 止まったら [困ったとき](#困ったとき) を見る。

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
| ドメイン (任意) | `example.com` | 入れないと、画面と MCP は Cloud Run の run.app の URL で受ける (既定の形。NS・証明書の手順は要らない)。入れると、`adgrams.example.com` (画面) と `mcp.adgrams.example.com` (MCP) ができる (独自ドメインの形)。IP を絞る決まりがある・独自ドメインが要る・組織ポリシーで Cloud Run を外に出せない、のどれかのときだけ入れる。後から変えると URL が変わる ([形を後から変えるとき](#形を後から変えるとき)) |
| リージョン | `asia-northeast1` | 東京 (`asia-northeast1`) か大阪 (`asia-northeast2`) だけ。**後から変えられない** |
| プロジェクト ID | `adgrams-prod-1234` | ADgrams だけを置く、新しいプロジェクト。**作るまで社外に出さない** |
| ADgrams を使う会社のドメイン | `example.com` | 運用者の Google アカウントのドメイン。社員なら誰でも画面の入口まで来られ、使えるのは ADgrams の管理者が `/admin/users` で足した人だけ ([3](#3-初期設定))。個人のドメイン (`gmail.com` など) は入れられない |
| MCP に届いてよい送り元 (任意。0〜5 個) | `160.79.104.0/21,153.61.208.0/20,203.0.113.10/32` | **ドメインを入れたときだけ**聞かれる。claude.ai の出口の 2 つ ([Anthropic の一覧](https://platform.claude.com/docs/en/api/ip-addresses)) と、会社の固定の IP。空にすると絞らない (既定の形は絞れない) |

途中で、次の人に頼む。先に声をかけておく。

| 頼む人 | 頼むこと | いつ |
|---|---|---|
| アナグラム | 配布用レジストリの読み取り ([1.2](#12-アナグラムに読み取りを頼む)) | いますぐ |
| 親のドメインの DNS を持つ人 | NS レコードの追加 ([2.6](#26-ns-レコードを足す))。独自ドメインのときだけ | 構築の日 |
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
 - 同じ版をやり直すと、前に展開したフォルダは消える。[診断](#診断) のファイルがあれば、先に手元に落とす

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

Cloud Shell を開き直したときは、先に [Cloud Shell が切れた](#cloud-shell-が切れた) のコマンドを貼る。

テストの環境なら、既定の形は、この install の `yes` の前に [テストの環境で建てるとき](#テストの環境で建てるとき) を行う (既定の形は、この 1 回で Firestore と KMS まで建てる)。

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

 - **リージョンは、後から変えられない。** ドメインは後から変えられるが、URL が変わる ([形を後から変えるとき](#形を後から変えるとき))。Enter の前に見直す
 - **既定の形 (ドメインを入れない)**: 1 回の install で終わる。NS も証明書の待ちも無い。変更の一覧と要約が出て、`yes` を求められる ([2.7](#27-2-回目の-install) と同じ確かめ方)。終わると画面の URL と MCP の URL が出る。[2.6](#26-ns-レコードを足す) と [2.7](#27-2-回目の-install) は飛ばして、すぐに [3](#3-初期設定) の 1 へ (最初の管理者を決める)
 - **独自ドメインの形**: NS レコードが出て止まる。**これは正常。** 出た NS を控えて、[2.6](#26-ns-レコードを足す) へ
 - **止まったら**: 出た文を [インストーラが止まった](#インストーラが止まった) で探す。直して実行し直すと、また聞かれることがある

### 2.6 NS レコードを足す

**独自ドメインのときだけ。** 既定の形は飛ばす。

1. 親のドメインの DNS を持つ人に、出た NS レコードを**すべて**、名前 `adgrams.<ドメイン>`・種類 NS で足してもらう
2. 反映を確かめる (数分〜数時間かかる)

```bash
dig @8.8.8.8 +short NS adgrams.<ドメイン>
```

 - インストーラが出した NS と同じ組が出たら、次へ。出なければ、少し待ってもう一度

### 2.7 2 回目の install

**独自ドメインのときだけ。** 既定の形は [2.5](#25-1-回目の-install) で終わっている。

テストの環境なら、先に [テストの環境で建てるとき](#テストの環境で建てるとき) を行う (独自ドメインの形)。

```bash
./installer/adgrams install --project="${PROJECT_ID}"
```

 - 何も聞かれない (1 回目の値を使う)
 - NS がもう一度出て止まったら、まだ反映していない。[2.6](#26-ns-レコードを足す) に戻る
 - 変更の一覧と要約が出て、`yes` を求められる
   - 要約に「作り直すもの・消すもの」が**無い**: `yes` と打つ
   - **ある**: 打たずに止め、アナグラムに知らせる
 - 終わるまで、最大 1 時間ほどかかる (証明書の待ち)
 - **できたら**: 画面の URL と MCP の URL (`https://mcp.adgrams.<ドメイン>/mcp`) が出る。送り元を絞ったときに 403 の話が出たら [MCP の動作確認が 403 になった](#mcp-の動作確認が-403-になった)
 - 最後に、ブラウザで画面の URL (`https://adgrams.<ドメイン>/`) を開く。Google でログインしてオンボーディングが出れば、構築は終わり。そのまま [3](#3-初期設定) の 1 で最初の管理者を決める

## 3. 初期設定

1. install が終わったら**すぐに**、画面の URL (インストーラの最後の出力。`terraform output app_url` でも分かる) を開き、オンボーディングで最初の ADgrams の管理者を決める。開いた人のメールが入っているので、管理者にする人のメール (1〜10 個) にして送る。開くのはクラウド管理者でなくてもよい (管理者にする人に URL を渡して、すぐ開いてもらう)。決めるまでは、社員の誰でも先に決められるので、間を空けない
2. ADgrams の管理者が、管理画面で媒体アプリの client id・client secret・developer token を入れる
3. ADgrams の管理者が、`/admin/users` で運用者のメールとロール (管理者・利用者) を入れて足し、画面の URL を伝える (ADgrams はメールを送らない)。足された人が画面を開くと、利用者になる
4. ADgrams の管理者が、運用者に案件とロールを割り当てる

 - 人を足す・止める・消すのは、ADgrams の管理者が `/admin/users` で行う。クラウド管理者が Cloud Shell で入力値を直す必要は無い
 - 足されていない社員は「ADgrams を使う許可がありません」で止まり、MCP も使えない
 - 管理者が全員いなくなったときと、オンボーディングで入れたメールを誤ったときは、クラウド管理者が Firestore を直して戻す ([ONBOARDING](../ONBOARDING.md#3-初期設定) の 5)

## 4. 本番のセキュリティの点検

使い始める前に、すべてに印を付ける。入力値は [入力値を直す](#入力値を直す) で直す。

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

### 形を後から変えるとき

既定の形と独自ドメインの形は、後から変えられる ([2 つの形](../design/infrastructure.md#2-つの形))。独自ドメインから既定へは、DNS のゾーンの `prevent_destroy` が止めるので、手で外す。画面と MCP の URL が変わるので、媒体アプリ (Google・Meta・Yahoo) の redirect URI と、claude.ai・Claude Code のコネクタの MCP の URL を、新しい URL (インストーラの最後の出力) で登録し直す。直さないと、媒体の連携は `redirect_uri_mismatch` で、コネクタは古い URL で失敗する。

 - 既定から独自ドメインへ: [入力値を直す](#入力値を直す) で `domain` を足し、`install` を実行する。NS の委任のところで止まるので、[2.6](#26-ns-レコードを足す)・[2.7](#27-2-回目の-install) を行う。そのあと、上のとおり redirect URI とコネクタを登録し直す
 - 独自ドメインから既定へ戻すと、Cloud Armor (IP ごとの上限・WAF の記録・path の絞り込み) と送り元の制限 (`mcp_allowed_source_ranges`) が無くなる ([脅威モデル](../design/threat-model.md))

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

## 困ったとき

### インストーラが止まった

出た文を下の表で探し、直してから**同じコマンドを実行し直す**。何度実行しても同じ結果になる。

| 出た文 | すること |
|---|---|
| 事前チェックで、直すものが … つ見つかりました | 並んだものをすべて直す |
| … の権限がありません | 実行する人に、このプロジェクトの `roles/owner` を付ける (グループからでもよい) |
| 課金が有効ではありません | [2.3](#23-プロジェクトを作る) の `gcloud billing projects link` を実行する |
| 組織ポリシー … | 組織の管理者に [組織ポリシー](#組織ポリシー) の表を見せ、このプロジェクトの例外を頼む |
| バケット … は、プロジェクト … のものではありません | 同じ名前のバケットを、ほかの人が先に作っている。別のプロジェクト ID で [2.3](#23-プロジェクトを作る) からやり直す |
| バケット … の持ち主を確かめられません | 上に出た gcloud のエラー (権限・ネットワーク) を直す |
| NS を問い合わせられませんでした (dig が失敗しました。独自ドメインのときだけ) | Cloud Shell から `8.8.8.8` に DNS で届くかを確かめる |
| adgrams-deployer になりすませません | 権限の反映を待っている。数分待つ |
| 配布用のレジストリから … のイメージを読めません | アナグラムに読み取りを頼む ([1.2](#12-アナグラムに読み取りを頼む)) |
| … のイメージの署名を、配布物の公開鍵で確かめられません | 続けない。[診断](#診断) のファイルを付けて、アナグラムに知らせる |
| IPv6 で Google の API (logging.googleapis.com) につながらず、インストーラが IPv6 を止められませんでした | インストーラは Cloud Shell では IPv6 を自分で止めて進む。Cloud Shell の外で実行したときと、`sudo` が無い・パスワードを求める・設定が効かないとき、[診断](#診断) (手元を変えないので止めない) では止まる。`sudo sysctl -w net.ipv6.conf.all.disable_ipv6=1 net.ipv6.conf.default.disable_ipv6=1` を実行してから、実行し直す |
| Google の API (logging.googleapis.com) に、IPv4 でも IPv6 でもつながりません | Cloud Shell のネットワークを確かめる。Cloud Shell を開き直してから ([Cloud Shell が切れた](#cloud-shell-が切れた))、実行し直す |
| plan を作れません・apply が失敗しました | 上に出た Terraform のエラーを直す |
| 証明書が効きません (独自ドメインのときだけ) | [2.6](#26-ns-レコードを足す) の `dig` と、`gcloud certificate-manager certificates list --project="${PROJECT_ID}"` の状態を見る |
| この配布物の版 (…) は、…に入れた版 (…) より古いので、install しません | 最後に install・update した版のフォルダで実行し直す。戻すなら [前の版に戻す](#前の版に戻す) |
| この配布物の版 (…) は、…に入れた版 (…) より新しいので、install しません | 版を上げるのは [更新](#更新) の update |
| 入れた版の記録 (…) が無いのに、adgrams-… が、この配布物 (…) とは別のイメージ (…) で動いています | そのフォルダで update を実行し、求められた版を打つ |
| Cloud Run のサービス adgrams-… があるかを確かめられません・Cloud Run の API が有効かを確かめられません | 上に出た gcloud のエラー (権限・ネットワーク) を直す |
| 入れた版の記録 (…) の版 (…) を読めません | 続けない。[診断](#診断) のファイルを付けて、アナグラムに知らせる |
| Error acquiring the state lock | [state のロックを外す](#state-のロックを外す) |
| Terraform の出力 … を読めません | `terraform output` が空か、https の URL でない。plan・apply が最後まで通ったかを確かめ、上に出た Terraform のエラーを直してから実行し直す |
| 動作確認が通りません (「送り元を絞っていない形では返らない答えです」を含む) | 既定の形と、送り元を絞っていない独自ドメインの形では、PRM と MCP が HTTP 403 を返さない。403 は Cloud Run の ingress や組織ポリシーなど、ADgrams の外の止め方が疑わしいので、[組織ポリシー](#組織ポリシー) と Cloud Run のログを見る。直したら実行し直す |
| Terraform のフォルダに、Terraform が自動で読む入力値のファイルがあります | 配布物の `infrastructure/terraform` に置いた `terraform.tfvars` などを消す |

### Cloud Shell が切れた

Cloud Shell を開き直し、止まったコマンドの版のフォルダに戻ってから、そのコマンドを実行し直す。`~/adgrams.env` の `VERSION` は、いま進めている版 (update の途中なら新しい版) にしておく。

```bash
source ~/adgrams.env && cd ~/adgrams-bundles/adgrams-${VERSION}
```

### MCP の動作確認が 403 になった

独自ドメインの形で、送り元 (`mcp_allowed_source_ranges`) を絞ったときだけの話。Cloud Shell の IP がそこに無いと、こうなる。インストーラは止まらずに終わる。`mcp_allowed_source_ranges` に入れた IP の端末 (会社の端末など) で、次を実行する。既定の形と、送り元を絞っていない独自ドメインの形では、この 403 は出ない。

```bash
MCP_BASE=<MCP の URL の /mcp より前。独自ドメインの形は https://mcp.adgrams.<ドメイン>、既定の形は https://adgrams-mcp-<プロジェクト番号>.<リージョン>.run.app>
curl -sS "${MCP_BASE}/.well-known/oauth-protected-resource/mcp"
curl -sS -o /dev/null -D - -X POST -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' --data '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"adgrams-installer","version":"1"}}}' "${MCP_BASE}/mcp"
```

 - 1 つ目: JSON の `authorization_servers` に `https://accounts.google.com` がある (末尾の `/` はあってもなくてもよい)
 - 2 つ目: 状態が 401 で、`www-authenticate` の頭がある
 - 2 つ目が 200 などの 2xx なら、MCP の認証が効いていない。**すぐに** MCP を止め (独自ドメインの形なら `mcp_allowed_source_ranges` も絞り)、アナグラムに知らせる

### state のロックを外す

`Error acquiring the state lock` で止まったときに行う。

1. ほかの人が、いま install・update を実行していないことを確かめる (動いている実行のロックを外すと、state が壊れる)
2. エラーの `Lock Info:` の `ID:` の値を控える
3. 最後に install・update した版のフォルダで、`<ロックの ID>` を替えて貼る

```bash
source installer/versions.env &&
  TF_DATA_DIR=~/.adgrams/tfdata/"${PROJECT_ID}" \
    GOOGLE_IMPERSONATE_SERVICE_ACCOUNT="adgrams-deployer@${PROJECT_ID}.iam.gserviceaccount.com" \
    ~/.adgrams/bin/terraform-"${TERRAFORM_VERSION}"/terraform -chdir=infrastructure/terraform force-unlock <ロックの ID>
```

4. 確かめを求められたら `yes` と打つ。外れたら、止まったコマンドを実行し直す

### 入力値を直す

入力値の正は、入力値のバケットの `terraform.tfvars.json`。取ってきて直し、戻してから install を実行し直す。

1. 取ってくる

```bash
rm -f ~/adgrams-inputs.json &&
  gcloud storage cp "gs://${PROJECT_ID}-adgrams-inputs/terraform.tfvars.json" ~/adgrams-inputs.json
```

2. 直す (保存は Ctrl+O → Enter、閉じるのは Ctrl+X)

```bash
nano ~/adgrams-inputs.json
```

3. 戻して、最後に install・update を終えた版のフォルダで install を実行し直す (update が途中で止まったままなら、前の版のフォルダ。先に update を終えてもよい)

```bash
gcloud storage cp ~/adgrams-inputs.json "gs://${PROJECT_ID}-adgrams-inputs/terraform.tfvars.json" &&
  ./installer/adgrams install --project="${PROJECT_ID}"
```

 - 変更の一覧が出たら、確かめてから `yes` と打つ
 - 名前と形は `infrastructure/terraform/variables.tf`。例は [test.tfvars.json](../../infrastructure/terraform/examples/test.tfvars.json) と [production.tfvars.json](../../infrastructure/terraform/examples/production.tfvars.json)
 - `images` は書かない (インストーラが作る)
 - 前の値も残っている (`gcloud storage ls --all-versions "gs://${PROJECT_ID}-adgrams-inputs/"`)

#### 後から変えられないもの

`domain` は、この表に無い。形を変える手順は [形を後から変えるとき](#形を後から変えるとき)。

変えると、事前チェック・plan・apply のどこかで止まる (plan では「Instance cannot be destroyed」と出る)。誤ったまま作ったら、[アンインストール](#アンインストール) して、別のプロジェクト ID で建て直すしかない。

| 入力値 | いつから変えられないか |
|---|---|
| `project_id` | はじめから |
| `region` | 1 回目の install の後 |
| `firestore_location`・`firestore_cmek`・`kms_protection_level` | 独自ドメインの形: 2 回目の install の後 (その前なら直せる)。既定の形: 1 回目の install で `yes` を打った後 (その前なら直せる) |
| `audit_bucket_locked` | `true` にした後 |

### 組織ポリシー

インストーラの事前チェックが次を調べる (読むために、このプロジェクトの `orgpolicy.googleapis.com` を有効にする)。引っかかったら、組織の管理者に、このプロジェクトの例外を頼む。

| 制約 | 要ること |
|---|---|
| `run.managed.requireInvokerIam` | 効いていないこと (ADgrams は Cloud Run の呼び出しの IAM を外す。既定の形では MCP を run.app で公開し、独自ドメインの形では LB の後ろに置く) |
| `run.allowedIngress` | 既定の形: `internal` と `all`。独自ドメイン: `internal` と `internal-and-cloud-load-balancing`。既定の形で `all` が許されていなければ、入力値に独自ドメインを入れて ALB の形で建てる |
| `run.allowedVPCEgress` | `all-traffic` が許されていること |
| `run.allowedBinaryAuthorizationPolicies` | Binary Authorization のポリシーを付けないサービスが許されていること |
| `gcp.resourceLocations` | リージョン (と Firestore の場所) が許されていること |
| `gcp.restrictNonCmekServices` | Cloud Storage・Cloud Logging・Artifact Registry・Cloud Run・Firestore に CMEK を求めないこと (Firestore は、入力値の `firestore_cmek` を `true` にすれば CMEK にできる) |
| `compute.restrictLoadBalancerCreationForTypes` | 独自ドメインの形のとき、`GLOBAL_EXTERNAL_MANAGED_HTTP_HTTPS` が許されていること |
| `iam.allowedPolicyMemberDomains` | 注意だけを出す。会社のドメイン (`iap_accessors`) が、許されたドメインのものであること |

### テストの環境で建てるとき

 - 独自ドメインの形: [2.7](#27-2-回目の-install) の前に、既定の形: [2.5](#25-1-回目の-install) の変更の一覧が出た後、`yes` を打たずに止めて、[入力値を直す](#入力値を直す) で `"kms_protection_level": "SOFTWARE"` と `"deletion_protection": false` を足す ([test.tfvars.json](../../infrastructure/terraform/examples/test.tfvars.json) と同じ)。既定の形は、足したら install を実行し直す (入力値はもう保存されている)。`yes` を打つと HSM と削除保護で建ち、`kms_protection_level` は後から変えられない
 - `audit_bucket_locked` は `false` (既定) のままにする
 - 本物の広告アカウントを使うなら、テストでも独自ドメインの形にして `mcp_allowed_source_ranges` を絞る (既定の形は絞れない)
 - 終わったら、[アンインストール](#アンインストール) でプロジェクトごと消す

### 診断

アナグラムに問い合わせるときに付けるファイルを作る。クラウドのものは何も変えない。

```bash
./installer/adgrams diagnose --project="${PROJECT_ID}"
```

 - 今のフォルダに `adgrams-diagnose-<時刻>.txt` ができる。Cloud Shell の「ダウンロード」で手元に落とし、アナグラムに送る
 - トークンや秘密鍵の形の値は消してあるが、ログの中のメールなどは残る。送る前に中を読む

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

## 信頼のしくみ

 - 信頼の起点は、zip の署名の 1 つだけ。アナグラムが Cloud KMS の鍵 (HSM) で署名する。git のタグには署名しない
 - 公開鍵は手順書 ([2.2](#22-配布物を取って確かめる) のコマンド) に埋めて手順書のサイトで渡し、フィンガープリントは契約の書類で渡す。どちらも zip とは別の経路。この文書は zip と配布用リポジトリにも入るが、そこから 2.2 を写さない (zip が差し替えられると、この文書もコマンドごと差し替わる)
 - 一度確かめて置いた公開鍵は、更新でもそのまま使う (手順書の公開鍵で上書きしない)
 - 公開鍵は版ごとには変わらない。替えるときも、アナグラムは契約の書類で新しいフィンガープリントを知らせる
 - zip の中には、同じ鍵の公開鍵 (`release-signing-key.pub.pem`) と、3 つのイメージ (api・mcp・frontend) の digest (`release.json`) が入っている。確かめた zip の中のものは、zip と一緒に信頼できる
 - インストーラには zip を確かめさせない。インストーラも zip の中にあるため
 - イメージは、同じ KMS の鍵で cosign が署名している。公開の Sigstore のサービス (Rekor・タイムスタンプ・TUF) は使わないので、インストーラは透明性ログを見ずに (`--insecure-ignore-tlog=true`)、配布物の公開鍵だけで確かめる
 - インストーラは、イメージの署名を確かめてから、digest のまま、あなたのプロジェクトの Artifact Registry に、あなた自身の権限で複製する。Cloud Run は digest で指したイメージを動かす (Binary Authorization は今回は使わない)
 - Terraform と cosign は、インストーラが `installer/versions.env` の版を取り、sha256 を照合してから使う。Cloud Shell に入っているものは使わない
 - アナグラムは、あなたのプロジェクトの権限を持たない

## インストーラがすること

1 回目の install:

1. 事前チェック: 入力値の形・リージョン・課金・権限 (`testIamPermissions`)・組織ポリシー (読む前に `orgpolicy.googleapis.com` を有効にする)。直すものをすべて並べて止まる
2. 版の確かめ: 配布物の版を、入力値のバケットの `deployed-release.json` (最後に install・update した版の記録) と比べ、同じ版のときだけ進む。記録が無いときは Cloud Run のサービスを読み、無ければ新しく建て、この配布物のイメージで動いていれば続きとして進み、別のイメージなら止まる
3. 土台: API を有効にし、`<プロジェクト ID>-adgrams-tfstate` と `<プロジェクト ID>-adgrams-inputs` のバケット、サービスアカウント `adgrams-deployer` (Terraform を実行する。今は `roles/owner`。要確認) と `adgrams-updater` (イメージを替える。`roles/run.developer`) を作る。実行した人に `adgrams-deployer` のなりすまし (`roles/iam.serviceAccountTokenCreator`) を付け、通るまで最大 10 分ほど待つ
4. 入力値を `terraform.tfvars.json` にして、入力値のバケットに置く (土台の後。2 回目からはここから読む。秘密は入れない)
5. ドメインを入れたときは、DNS のゾーンと Artifact Registry だけを作り (`terraform apply -target`)、NS を出して止まる。入れないときは、Artifact Registry だけを作り、止まらずに 2 回目の内容へ続く

2 回目の install (既定の形は、1 回目の続きとして同じ実行で行う):

1. (独自ドメインのときだけ) 委任を `8.8.8.8` に聞いて確かめる
2. 3 つのイメージの署名を確かめ、digest のまま `<リージョン>-docker.pkg.dev/<プロジェクト ID>/adgrams` に複製し、複製した先でも確かめる。署名ごと先にあるものは飛ばす
3. `adgrams-deployer` として plan を出し (変わる値もそのまま出る)、要約の後に `yes` と打ったときだけ apply する
4. `adgrams-updater` に、実行用のサービスアカウントの `roles/iam.serviceAccountUser` と、レジストリへの書き込みを付ける
5. 配布物の `release.json` を `deployed-release.json` に置く
6. 動作確認: (独自ドメインのときだけ証明書を待ち、)Terraform の出力 `app_url`・`mcp_url` の URL で、MCP の Protected Resource Metadata が `https://accounts.google.com` を返すことと、トークンの無い `/mcp` が 401 を返すことを確かめる。終わりに、画面の URL と MCP の URL を出す

update:

1. 実行した人に、`adgrams-deployer` と `adgrams-updater` のなりすましを付ける
2. 新しい版のイメージを確かめて複製する
3. plan を出し、差分があれば `yes` と打ったときだけ apply する
4. `adgrams-updater` として、3 つのサービスを api・mcp・frontend の順に、新しい版のイメージ (digest) に替える
5. `deployed-release.json` をこの版にして、動作確認をする

 - 版を指定する引数は無い。実行した配布物の版 (`release.json`) にする
 - 記録より古い版のときと、記録が無いときは、替える先の版を打たせる (端末で実行したときだけ)
 - 4 で止まったら、3 つの今の版を Cloud Run から読んで出す。1〜3 で止まったら、サービスは前の版のまま
 - まだ無いもの: 今の版から直接上げられるかの確かめと、データの移行のジョブ

## 要確認

本物の Google Cloud と GitHub で、まだ確かめていないこと。最初の導入 (アナグラムの環境) で確かめ、結果をこの文書とインストーラに戻す。

インストーラ (顧客の側):

 - `cosign save` と `cosign load` で、署名ごと Artifact Registry に複製でき、複製した先で `cosign verify` が通るか
 - Artifact Registry が OCI の referrers API に応じるか。応じないと署名は `sha256-<hex>` の tag に置かれ、tag の上書きの禁止 (immutable tags) と、やり直しのときにぶつからないか
 - 事前チェックの権限の名前 (13 個) が、`testIamPermissions` にすべて受け付けられるか (違う名前があると、HTTP 400 で「確かめられませんでした」になる)
 - 組織ポリシーの `--effective` の答えの形 (`spec.rules`)
 - 事前チェックが `orgpolicy.googleapis.com` を有効にした直後に、組織ポリシーを読めるか (読めなければ、注意を出して進む)
 - Cloud Run の `describe` の答えの形 (v1 の `spec.template.spec.containers[0].image`・`status.latestCreatedRevisionName`、リビジョンの `spec.containers[0].image`) と、サービスが無いときの文 (`Cannot find service [<名前>]`)。install の版の確かめ・update の途中の失敗の報告・diagnose が読む
 - 最初の権限の付与から、なりすましが通るまでの時間 (待つのは 10 分)
 - `gcloud storage buckets create` と `update` が、値の無い `--public-access-prevention` を受けるか
 - Cloud Shell で、gcloud のアカウントと Terraform の既定の認証情報が同じ人になるか
 - ロックした監査ログのバケットがあるとき、プロジェクトの削除がどうなるか
 - コネクタ用のクライアントのリダイレクト URI と、Claude Code のコマンドの形
 - 新しい版で provider が上がった後に、前の版の配布物で戻せるか (前の版の Terraform が state を読めずに止まるかもしれない)
 - `asia-northeast2` (大阪) で、使う機能 (FQDN ルール・HSM の鍵など) がすべて使えるか
 - apply の途中で Cloud Shell が切れて残った state のロックを、[state のロックを外す](#state-のロックを外す) の `force-unlock` で、本物の Cloud Storage の backend から外せるか
 - `adgrams-deployer` に要るロール (本物の plan から並べ、`roles/owner` から絞る)
 - Google Auth Platform の画面の名前と流れ ([2.4](#24-oauth-クライアントを作る))
 - 既定の形で、`adgrams update` が `adgrams-updater` (`roles/run.developer`) として、IAP を付けた Frontend のイメージを `gcloud run services update --image` で替えられるか

リリース (アナグラムの側。アナグラムの配布の手順書に書く):

 - GitHub Actions から、Workload Identity でリリース用のサービスアカウントになれるか
 - cosign の `gcpkms://` での署名が、リリース用のサービスアカウントの権限 (署名・公開鍵の読み取り・鍵の参照) で通るか
 - `gcloud kms asymmetric-sign` と `get-public-key` が、本物の認証で通るか
 - Artifact Registry への push と digest の受け取り、tag の上書きの禁止の下での cosign の署名の置き場所
 - 本物の token で、配布用リポジトリへの push と Release の作成が通るか
 - 組織の外の顧客の主体に、配布用レジストリの読み取りを付けられるか (アナグラムの組織のドメイン制限付き共有)
