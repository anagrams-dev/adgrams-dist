# ADgrams の手順書 (クラウド管理者)

自社の Google Cloud に ADgrams を建てる手順。**上から順に、1 つずつ行う。** 止まったら [困ったとき](troubleshooting.md) を見る。

> [!IMPORTANT]
> [2.2](#22-adgrams-コマンドをインストール) のブロックは、**手順書のサイトの文書から写す** (サイトができるまでは、アナグラムから契約の書類などで受け取ったブロックを使う)。zip や配布用リポジトリの中のこの文書からは写さない (コマンドごと書き換えられると、見比べが効かない)。その Cloud Shell で初めて adgrams を実行するとき (update でも) に出るフィンガープリントを、**契約の書類**と見比べる。メールやチャットで届いたものは使わない。

この手順書は、既定の形 (画面と MCP を Cloud Run の run.app の URL で受ける) で書く。構築は 1 時間ほどかかる。

## 1. 事前の準備

### 1.1 値と、頼む人を決める

| 決めること | 例 | 注意 |
|---|---|---|
| ADgrams のドメイン (任意) | `adgrams.example.com` (会社のドメインのサブドメイン) か `adgrams.jp` (ADgrams のために取ったドメイン) | 入れないと、画面と MCP は Cloud Run の run.app の URL で受ける (既定の形。A レコード・証明書の手順は要らない)。入れると、画面は `https://<ADgrams のドメイン>`、MCP は `https://mcp.<ADgrams のドメイン>/mcp` になる (独自ドメインの形)。IP を絞る決まりがある・独自ドメインが要る・組織ポリシーで Cloud Run を外に出せない、のどれかのときだけ入れる。**会社のドメインそのもの (メールやサイトに使っている `example.com`) は入れない** (下の「ADgrams を使う人の Google アカウントのドメイン」と同じ値は、インストーラが断る)。専用に取るドメインは、会社の名義で取り、自動更新と登録事業者のロックを有効にする (失効すると、他人が取り直して ADgrams の URL を名乗れる)。後から変えると URL が変わる ([形を後から変えるとき](troubleshooting.md#形を後から変えるとき)) |
| リージョン | `asia-northeast1` | 東京 (`asia-northeast1`) か大阪 (`asia-northeast2`) だけ。**後から変えられない** |
| プロジェクト ID | `adgrams-prod-1234` | ADgrams だけを置く、新しいプロジェクト。**作るまで社外に出さない** |
| ADgrams を使う人の Google アカウントのドメイン | `example.com` | 運用者の Google アカウントのメールアドレスの `@` より後ろ (`tanaka@example.com` なら `example.com`)。会社のサイトのドメインと違うことがある。社員なら誰でも画面の入口まで来られ、使えるのは ADgrams の管理者が画面で足した人だけ。個人のドメイン (`gmail.com` など) は入れられない |
| MCP に届いてよい送り元 (任意。0〜5 個) | `160.79.104.0/21,153.61.208.0/20,203.0.113.10/32` | **ドメインを入れたときだけ**聞かれる。claude.ai の出口の 2 つ ([Anthropic の一覧](https://platform.claude.com/docs/en/api/ip-addresses)) と、会社の固定の IP。空にすると絞らない (既定の形は絞れない) |

途中で、次の人に頼む。先に声をかけておく。

| 頼む人 | 頼むこと | いつ |
|---|---|---|
| アナグラム | 配布用レジストリの読み取り ([1.2](#12-アナグラムに読み取りを頼む)) | いますぐ |
| 会社のドメインの DNS を持つ人 (専用のドメインなら、登録事業者の画面を操作する人) | A レコード 2 つの追加 (install が出す)。独自ドメインのときだけ | 構築の日 |
| 組織の管理者 | 組織ポリシーの例外 (事前チェックで止まったときだけ) | 構築の日 |
| 最初の ADgrams の管理者になる人 | 画面を開いて、管理者を決める (install が終わったらすぐ) | 構築の日 |
| Google Workspace の管理者 | OAuth クライアントを信頼済みにする (install の最後に出る) | 構築の後 |
| claude.ai の組織のオーナー | コネクタの追加 (install の最後に出るものを渡す) | 構築の後 |

### 1.2 アナグラムに読み取りを頼む

 - Cloud Shell で使うあなたのアカウントか、それが入ったグループのメールを、アナグラムに伝える
 - グループを勧める (更新を別の人がするときに、頼み直さずに済む)

## 2. 構築

### 2.0 プロジェクトを作る

ADgrams 用のプロジェクトをもう作り、請求先アカウントもつないであるときは、飛ばす。

コンソールの [プロジェクトの作成](https://console.cloud.google.com/projectcreate) で作る。

 - プロジェクト ID は「編集」を押して、[1.1](#11-値と頼む人を決める) で決めたものにする
 - 「請求先アカウント」は、ADgrams の費用を払うものを選ぶ。出ないときは、作った後に [お支払い](https://console.cloud.google.com/billing/linkedaccount) でつなぐ
 - 「場所」は、会社の組織 (かフォルダ) にする
 - 作ったら、[2.4](#24-install-する) まで続けて進める (間が空くと、ほかの人がインストーラのバケットの名前を先に取れる)

### 2.1 Cloud Shell を開く

コンソールの上で ADgrams 用のプロジェクトを選び、右上の「Cloud Shell をアクティブにする」で開く。

 - このプロジェクトの `roles/owner` を持つアカウント (作った人には付いている) で開く
 - `adgrams` は、Cloud Shell で選んでいるプロジェクトに建てる。開き直すときも、プロジェクトを選んでから開く

### 2.2 adgrams コマンドをインストール

**初回だけ**、「adgrams コマンドのインストール」を貼る。

<details><summary><b>adgrams コマンドのインストール</b></summary>

```bash
mkdir -p ~/bin && cat >~/bin/.adgrams.new <<'ADGRAMS_LAUNCHER' &&
#!/usr/bin/env bash
# ADgrams のランチャ。配布物を取り、置いた公開鍵で署名を確かめて展開し、中のインストーラに引数を渡す
set -euo pipefail
umask 077

DIST_REPOSITORY="anagrams-dev/adgrams-dist"
BUNDLES_DIR="${HOME}/adgrams-bundles"
KEY_FILE="${BUNDLES_DIR}/release-signing-key.pub.pem"
VERSION_RE='^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$'
TEMP_DIRS=()
TEMP_DIR=""
BUNDLE=""

launcher_public_key() {
  cat <<'KEY'
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE8TuuCA0eUGi6/lB+mWa5xT7J/rgl
82+hC4If5R3NHVpCgZ87HJ/rqgzkWZqQk3cEVCakZUE4mh94xKDXtm23DA==
-----END PUBLIC KEY-----
KEY
}

say() { printf '%s\n' "$*" >&2; }
die() {
  say "エラー: $*"
  exit 1
}

usage() {
  cat >&2 <<'EOF'
使い方: adgrams <コマンド> [--version=<版>] [--project=<プロジェクト ID>]

コマンド:
  install    建てる (独自ドメインの形で A レコードを足した後も、同じ版で続きを進める)
  update     更新する。前の版に戻すときは --version=<戻す版> を付ける
  diagnose   診断の情報を、いまのフォルダに書き出す
  fetch      配布物を取って確かめ、展開したフォルダを出すだけ

--version を省くと、配布用リポジトリの最新の版を使う。実行し直すときは、最初に出た版を --version=<その版> で付ける。
~/adgrams-bundles に adgrams-<版>.zip と .sig があれば、取らずに使う。
EOF
}

cleanup() {
  if [ "${#TEMP_DIRS[@]}" -gt 0 ]; then rm -rf "${TEMP_DIRS[@]}"; fi
  TEMP_DIRS=()
}

require_cmd() {
  local cmd
  for cmd in "$@"; do
    command -v "${cmd}" >/dev/null 2>&1 || die "${cmd} が見つかりません。Cloud Shell で実行してください。"
  done
}

stdin_is_terminal() {
  [ -t 0 ]
}

# 置き場の中に一時のフォルダを作り、TEMP_DIR に入れる (mv が同じファイルシステムの中で済む)
temp_dir() {
  TEMP_DIR="$(mktemp -d "${BUNDLES_DIR}/.tmp.XXXXXX")"
  TEMP_DIRS+=("${TEMP_DIR}")
}

# 初回だけ、契約の書類と見比べてから置く。置いた公開鍵は上書きしない
ensure_key() {
  local mine saved digest answer
  mine="$(launcher_public_key | openssl pkey -pubin 2>/dev/null)" || die "このランチャの公開鍵を読めません。手順書のブロックを貼り直してください。"
  mkdir -p "${BUNDLES_DIR}"
  if [ -e "${KEY_FILE}" ]; then
    saved="$(openssl pkey -pubin -in "${KEY_FILE}" 2>/dev/null)" || saved=""
    if [ -z "${saved}" ] || [ "${saved}" != "${mine}" ]; then
      die "置いた公開鍵 (${KEY_FILE}) が、このランチャの公開鍵と違うか、読めません。鍵を替えたと契約の書類で知らされたときだけ、${KEY_FILE} を消してから実行し直してください。それ以外は、アナグラムに知らせてください。"
    fi
    return 0
  fi
  digest="$(launcher_public_key | openssl pkey -pubin -outform DER | openssl dgst -sha256)"
  say "配布物の署名を確かめる公開鍵のフィンガープリント (SHA-256):"
  say "  ${digest##*= }"
  stdin_is_terminal || die "フィンガープリントの確かめは、端末で答えてください。標準入力が端末ではありません (パイプなどで動かしています)。"
  say "契約の書類のフィンガープリントと同じなら yes と打ってください (違えば、何も置かずに止まります。アナグラムに知らせてください):"
  answer=""
  read -r answer || true
  [ "${answer}" = yes ] || die "yes ではないので、公開鍵を置かずに止まります。"
  temp_dir
  printf '%s\n' "${mine}" >"${TEMP_DIR}/key.pem"
  mv "${TEMP_DIR}/key.pem" "${KEY_FILE}"
  say "公開鍵を ${KEY_FILE} に置きました。次からは、この公開鍵で確かめます。"
}

latest_version() {
  local url version
  url="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/${DIST_REPOSITORY}/releases/latest")" ||
    die "配布用リポジトリの最新の版を読めません。通信を確かめるか、--version=<版> を付けてください。"
  version="${url##*/}"
  [[ "${version}" =~ ${VERSION_RE} ]] ||
    die "配布用リポジトリの最新の版を読めません (${url})。--version=<版> を付けてください。"
  printf '%s\n' "${version}"
}

verify() {
  openssl dgst -sha256 -verify "${KEY_FILE}" -signature "$2" "$1" >&2
}

# fetch_bundle <版>: 確かめた zip を展開し、そのフォルダを BUNDLE に入れる
fetch_bundle() {
  local version="$1" zip sig dir base unpacked
  zip="${BUNDLES_DIR}/adgrams-${version}.zip"
  sig="${zip}.sig"
  if [ -f "${zip}" ] && [ -f "${sig}" ]; then
    say "${zip} と .sig があるので、取らずに使います。"
    verify "${zip}" "${sig}" ||
      die "${zip} の署名を確かめられません。展開しません。zip と .sig を消して、アナグラムに知らせてください。"
  else
    say "ADgrams ${version} の配布物を取ります。"
    temp_dir
    dir="${TEMP_DIR}"
    base="https://github.com/${DIST_REPOSITORY}/releases/download/${version}"
    if ! curl -fsSL -o "${dir}/bundle.zip" "${base}/adgrams-${version}.zip" ||
      ! curl -fsSL -o "${dir}/bundle.zip.sig" "${base}/adgrams-${version}.zip.sig"; then
      die "ADgrams ${version} の配布物を取れません。版と通信を確かめてください。GitHub につながらないときは、アナグラムから受け取った zip と .sig を ~/adgrams-bundles に置いてください。"
    fi
    verify "${dir}/bundle.zip" "${dir}/bundle.zip.sig" ||
      die "取った配布物の署名を確かめられません。展開しません。アナグラムに知らせてください。"
    mv "${dir}/bundle.zip.sig" "${sig}"
    mv "${dir}/bundle.zip" "${zip}"
  fi
  # 前に展開したフォルダが変わっていても使わないように、毎回展開し直す
  temp_dir
  dir="${TEMP_DIR}"
  unzip -q "${zip}" -d "${dir}" || die "${zip} を展開できません。"
  unpacked="${dir}/adgrams-${version}"
  [ -x "${unpacked}/installer/adgrams" ] || die "${zip} に adgrams-${version}/installer/adgrams がありません。"
  rm -rf "${BUNDLES_DIR:?}/adgrams-${version}"
  mv "${unpacked}" "${BUNDLES_DIR}/adgrams-${version}"
  BUNDLE="${BUNDLES_DIR}/adgrams-${version}"
}

main() {
  local command="${1:-}" version="" version_given=0 arg
  local -a args=()
  case "${command}" in
    "")
      usage
      exit 2
      ;;
    -h | --help | help)
      usage
      return 0
      ;;
  esac
  shift
  # 前のランチャでも新しい版のインストーラが動くように、--version のほかは手を付けずに渡す
  for arg in "$@"; do
    case "${arg}" in
      --version=*)
        version="${arg#--version=}"
        version_given=1
        ;;
      *) args+=("${arg}") ;;
    esac
  done
  # 空の値を、最新の版に読み替えない (前の版に戻すつもりの update が、上げてしまわないように)
  if [ "${version_given}" -eq 1 ] && [ -z "${version}" ]; then
    die "--version の値が空です。--version=<版> (例 v0.2.1) の形で付けてください。"
  fi
  if [ -n "${version}" ] && [[ ! "${version}" =~ ${VERSION_RE} ]]; then
    die "--version の値が版の形 (例 v0.2.1) ではありません: ${version}"
  fi

  require_cmd curl openssl unzip
  # 置き場の版のフォルダは実行のたびに作り直すので、その中にいたら、消えたフォルダで動かないように先に移る
  case "${PWD}/" in "${BUNDLES_DIR}/adgrams-"*)
    cd "${HOME}"
    say "版のフォルダは作り直すので、${HOME} に移ってから動かします (診断のファイルも ${HOME} にできます)。"
    ;;
  esac
  trap cleanup EXIT
  ensure_key
  if [ -z "${version}" ]; then version="$(latest_version)"; fi
  say "ADgrams ${version} を使います。実行し直すときは --version=${version} を付けてください (途中で新しい版が出ても、版がずれないように)。"
  fetch_bundle "${version}"
  cleanup
  if [ "${command}" = fetch ]; then
    printf '%s\n' "${BUNDLE}"
    return 0
  fi
  exec "${BUNDLE}/installer/adgrams" "${command}" "${args[@]}"
}

# テストは読み込んで関数を差し替える
if [ "${BASH_SOURCE[0]}" = "$0" ]; then main "$@"; fi
ADGRAMS_LAUNCHER
  chmod 700 ~/bin/.adgrams.new && mv ~/bin/.adgrams.new ~/bin/adgrams && echo "~/bin/adgrams を置きました"
```

</details>

`~/bin/adgrams を置きました` と出れば終わり。

### 2.3 OAuth クライアントを作る

コンソールで、ADgrams 用のプロジェクトに OAuth の構成と、コネクタ用のクライアントを作る (媒体連携用のクライアントは、install の最後の案内で作る)。

<details><summary>1. Google Auth Platform を開き、上のプロジェクトが ADgrams 用のものになっていることを確かめて「開始」を押す</summary>

[Google Auth Platform](https://console.cloud.google.com/auth/overview) を開く。

![Google Auth Platform の概要。「開始」のボタン](images/auth-start.png)

</details>

<details><summary>2. アプリ名に <code>ADgrams</code> を入れ、サポートのメールを選んで「次へ」</summary>

![アプリ情報](images/auth-app-info.png)

</details>

<details><summary>3. 対象を「内部」にして「次へ」</summary>

![対象は「内部」](images/auth-audience.png)

 - 運用者が組織の外の Google アカウントのときは「外部」になり、審査が要る

</details>

<details><summary>4. 連絡先のメールを入れて「次へ」、ポリシーに同意して「作成」</summary>

![連絡先情報](images/auth-contact.png)

![ポリシーへの同意と作成](images/auth-finish.png)

</details>

<details><summary>5. 「クライアント」→「クライアントを作成」で、コネクタ用 (claude.ai) を作る</summary>

種類は「ウェブ アプリケーション」、名前は `ADgrams コネクタ (claude.ai)`。承認済みのリダイレクト URI に `https://claude.ai/api/mcp/auth_callback` と `https://claude.com/api/mcp/auth_callback` を足し、「このクライアントを AI 搭載エージェントに使用する」に印を付けて「作成」。

![コネクタ用のクライアント](images/client-connector.png)

</details>

<details><summary>6. 出たクライアント ID と secret を控える</summary>

![作成したクライアントの ID と secret](images/client-secret.png)

 - **secret は、この画面を閉じると二度と見られない。** ここで控え、claude.ai の組織のオーナーにだけ渡す (install の最後に案内が出る)。インストーラ・チャット・チケットに貼らない
 - ID は [2.4](#24-install-する) で入れる
 - Claude Code も使うなら、コネクタ用 (Claude Code) を種類「デスクトップ アプリ」で作る (要確認)

</details>

### 2.4 install する

Cloud Shell で実行する。

```bash
~/bin/adgrams install
```

出る問いと案内のとおりに進める。[1.1](#11-値と頼む人を決める) で決めた値と、[2.3](#23-oauth-クライアントを作る) のコネクタ用 (claude.ai) のクライアント ID を使う。終わると、画面の URL と MCP の URL、続けてすること、本番の点検の注意が出るので、そのとおりに行う。

 - 止まったら、出た文を [インストーラが止まった](troubleshooting.md#インストーラが止まった) で探す
 - テストの環境なら、先に [テストの環境で建てるとき](troubleshooting.md#テストの環境で建てるとき) を読む

## 更新

アナグラムから新しい版を知らされたら行う。

1. 最新の版に上げる。アナグラムから知らされた版にするときは `--version=<新しい版>` を付ける

```bash
~/bin/adgrams update
```

 - 最後に本番の点検の注意が出たら、直す
 - 実行する人に要るもの: このプロジェクトの `roles/owner` と、配布用レジストリの読み取り ([1.2](#12-アナグラムに読み取りを頼む))
 - **止まったら**: 上のエラーを直し、**同じ版で** (`--version=<その版>` を付けて) 同じコマンドを実行し直す。途中で新しい版が出ても、版がずれない

2. ADgrams の管理者に、版を上げたことを伝える (新しい版で増えた勧めの行を、管理画面の「一般に許す一覧」で採るかを決めてもらう)

### 前の版に戻す

1. `~/bin/adgrams update --version=<戻す先の版>` を実行し、求められたら戻す先の版を打つ
2. 要約 (とくに作り直す・消すもの) を見てから `yes` と打つ

 - install では戻せない
 - Cloud Run のコンソールでリビジョンを戻さない (3 つのサービスの版がずれる)
 - 管理画面に「一般に許す一覧」が無い版に戻すと、一般に許す変更は戻した版の行で決まる。会社が外した行が効き直し、足した行は効かなくなる。戻す前に、ADgrams の管理者と確かめる

## アンインストール

テストの後や解約のときは、プロジェクトを削除する (コンソールか `gcloud projects delete <プロジェクト ID>`)。

 - 独自ドメインの形なら、DNS の A レコード 2 つ (`<ADgrams のドメイン>` と `mcp.<ADgrams のドメイン>`) も消す (残すと、手放した IP を得た人がこの名前を名乗れる)
 - 専用に取ったドメインを手放すなら、その前に、媒体アプリの redirect URI と、claude.ai のコネクタを消す

## ほかの文書

 - [困ったとき](troubleshooting.md): インストーラが止まった・Cloud Shell が切れた・入力値を直す・形を後から変えるとき・組織ポリシー・テストの環境・診断
