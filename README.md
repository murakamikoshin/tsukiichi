# つきいちアルバム

記念日ごとに、同じ構図で1枚ずつ撮りためていく iPhone アプリ。
子どもの月齢、ペット、ふたりの記念日などを登録すると、その日の朝に通知が来る。
前回の写真をカメラに薄く重ねて構図を合わせ、たまった写真をタイムラプスの動画や見くらべで楽しむ。

- 写真・メモ・アルバムは端末の中だけ(サーバーなし、広告なし、解析なし)
- 無料はアルバム1つまで、動画の左下にアプリ名。買い切りの Pro で無制限・ロゴなし(サブスクなし)
- iPhone 専用、縦向き、iOS 17 以上

## 置き場所

| 場所 | 中身 |
|---|---|
| `App/Tsukiichi/` | アプリ本体(SwiftUI)。外部ライブラリなし |
| `UITests/` | シミュレーターで画面をひととおり操作するテスト。ストア用のスクショもここで撮る |
| `ci/demo/` | スクショに入れる見本の「写真」。`make.py` で描いた絵で、他人の写真や素材は使っていない |
| `store/` | ストアに出す文(`ja.json`)、審査メモ、スクショ(`screenshots/`)、Pro の審査用の画像 |
| `tools/` | App Store Connect API のスクリプト。鍵は持たず、app-builder から動かす |
| `prototype/index.html` | ブラウザで動く Web 版。画面と文言の元。1ファイルで完結 |
| `project.yml` | XcodeGen の設定。`.xcodeproj` はリポジトリに入れない |
| `.github/workflows/build-check.yml` | 署名なしのコンパイル確認(push のたび) |
| `.github/workflows/ui-check.yml` | シミュレーターでの通し確認(手動)。画像と記録は `ci-shots` ブランチに置く |

## ビルドと TestFlight

手元の Mac(Xcode 15.2)ではなく、GitHub Actions の Xcode 26 で行う。
**このリポジトリに鍵は置かない。** 署名と TestFlight への送信は、鍵を持っている共通のリポジトリ murakamikoshin/app-builder から動かす。

```
# コンパイルだけ確かめる(push のたびに自動でも動く)
gh workflow run build-check.yml -R murakamikoshin/tsukiichi --ref main

# シミュレーターで通し確認(落ちないか、Pro の画面が出るか)とスクショの撮り直し
gh workflow run ui-check.yml -R murakamikoshin/tsukiichi --ref main

# TestFlight へ送る(ビルド番号は 1000 + app-builder の実行番号)
gh workflow run testflight.yml -R murakamikoshin/app-builder --ref main -f app=tsukiichi
```

app-builder のビルドは、始めに CI が作った開発用の証明書を取り消す。ほかのアプリの TestFlight のビルドが動いているときは避ける。

## App Store Connect

アプリは登録済み(バンドル ID `com.koshin.tsukiichi`、Apple ID 6854586926)。課金は非消耗型の Pro が1つ(`com.koshin.tsukiichi.pro`、480円)。

```
# 今の状態を読むだけ
gh workflow run asc.yml -R murakamikoshin/app-builder --ref main -f app=tsukiichi -f script=tools/asc_status.mjs

# 説明文・キーワード・カテゴリ・年齢制限・審査メモ・スクショ・Pro の審査用の画像・ビルドの選択
# 何を動かすかは ci/asc_setup.json の steps に書く(ビルドの番号も同じファイル)
gh workflow run asc.yml -R murakamikoshin/app-builder --ref main -f app=tsukiichi -f script=tools/asc_setup.mjs
```

API でできないものは、App Store Connect の画面で入れた: App のプライバシー(データを収集しない)、アプリの値段(無料)、
最初の課金をバージョンに付けること、審査への提出。

- プライバシーポリシー: https://koshinstudio.com/tsukiichi/privacy/
- サポート: https://koshinstudio.com/tsukiichi/contact/
- 配信する国: 弾幕メーカーと同じ(中国本土だけ出していない)

## スクショの作り直し

1. `python3 ci/demo/make.py` で見本の絵を作る(絵を変えるときだけ)
2. `ui-check.yml` を動かす。`ci-shots` ブランチに、シミュレーター(iPhone 17 Pro Max)で撮った本物の画面が置かれる
3. `python3 store/compose.py <ci-shots の中身を置いたフォルダ>` で、一言を足した6枚を `store/screenshots/` に作る
4. `ci/asc_setup.json` の steps に `shots` を入れて `asc_setup.mjs` を動かす

## 見た目の決まり

`design/DESIGN.md` にまとめてある。要点:

- 並べ方と部品は iOS の標準(ナビゲーション、フォーム、シート、切り替え)。文字は端末の書体
- 見せ場は2つ: 布張りのアルバムの表紙の色(6色)と、フィルムカメラの日付の焼き込み(7セグメントの DSEG7、OFL)
- オレンジは日付にだけ使う。ボタンには使わない
- 色は `design/palette.mjs` が Leonardo でコントラスト比から計算し、`App/Tsukiichi/Palette.swift` と Web 版の変数に書き出す
- アイコンは SF Symbols。絵文字は使わない
