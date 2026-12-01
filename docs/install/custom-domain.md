# 独自ドメインの形の手順

独自ドメインの形 (入力値に `domain` を入れた) のときだけの手順。既定の形は [手順書](README.md) だけで終わる。

## 2.6 NS レコードを足す

**独自ドメインのときだけ。** 既定の形は飛ばす。

1. 親のドメインの DNS を持つ人に、出た NS レコードを**すべて**、名前 `adgrams.<ドメイン>`・種類 NS で足してもらう
2. 反映を確かめる (数分〜数時間かかる)

```bash
dig @8.8.8.8 +short NS adgrams.<ドメイン>
```

 - インストーラが出した NS と同じ組が出たら、次へ。出なければ、少し待ってもう一度

## 2.7 2 回目の install

**独自ドメインのときだけ。** 既定の形は [2.5](README.md#25-1-回目の-install) で終わっている。

テストの環境なら、先に [テストの環境で建てるとき](troubleshooting.md#テストの環境で建てるとき) を行う (独自ドメインの形)。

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
 - 最後に、ブラウザで画面の URL (`https://adgrams.<ドメイン>/`) を開く。Google でログインしてオンボーディングが出れば、構築は終わり。そのまま [3](README.md#3-初期設定) の 1 で最初の管理者を決める

## 形を後から変えるとき

既定の形と独自ドメインの形は、後から変えられる ([2 つの形](../design/infrastructure.md#2-つの形))。独自ドメインから既定へは、DNS のゾーンの `prevent_destroy` が止めるので、手で外す。画面と MCP の URL が変わるので、媒体アプリ (Google・Meta・Yahoo) の redirect URI と、claude.ai・Claude Code のコネクタの MCP の URL を、新しい URL (インストーラの最後の出力) で登録し直す。直さないと、媒体の連携は `redirect_uri_mismatch` で、コネクタは古い URL で失敗する。

 - 既定から独自ドメインへ: [入力値を直す](troubleshooting.md#入力値を直す) で `domain` を足し、`install` を実行する。NS の委任のところで止まるので、[2.6](#26-ns-レコードを足す)・[2.7](#27-2-回目の-install) を行う。そのあと、上のとおり redirect URI とコネクタを登録し直す
 - 独自ドメインから既定へ戻すと、Cloud Armor (IP ごとの上限・WAF の記録・path の絞り込み) と送り元の制限 (`mcp_allowed_source_ranges`) が無くなる ([脅威モデル](../design/threat-model.md))

## MCP の動作確認が 403 になった

独自ドメインの形で、送り元 (`mcp_allowed_source_ranges`) を絞ったときだけの話。Cloud Shell の IP がそこに無いと、こうなる。インストーラは止まらずに終わる。`mcp_allowed_source_ranges` に入れた IP の端末 (会社の端末など) で、次を実行する。既定の形と、送り元を絞っていない独自ドメインの形では、この 403 は出ない。

```bash
MCP_BASE=<MCP の URL の /mcp より前。独自ドメインの形は https://mcp.adgrams.<ドメイン>、既定の形は https://adgrams-mcp-<プロジェクト番号>.<リージョン>.run.app>
curl -sS "${MCP_BASE}/.well-known/oauth-protected-resource/mcp"
curl -sS -o /dev/null -D - -X POST -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' --data '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"adgrams-installer","version":"1"}}}' "${MCP_BASE}/mcp"
```

 - 1 つ目: JSON の `authorization_servers` に `https://accounts.google.com` がある (末尾の `/` はあってもなくてもよい)
 - 2 つ目: 状態が 401 で、`www-authenticate` の頭がある
 - 2 つ目が 200 などの 2xx なら、MCP の認証が効いていない。**すぐに** MCP を止め (独自ドメインの形なら `mcp_allowed_source_ranges` も絞り)、アナグラムに知らせる
