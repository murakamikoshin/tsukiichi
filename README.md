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
| `prototype/index.html` | ブラウザで動く Web 版。画面と文言の元。1ファイルで完結 |
| `project.yml` | XcodeGen の設定。`.xcodeproj` はリポジトリに入れない |
| `.github/workflows/build-check.yml` | 署名なしのコンパイル確認(push のたび) |
| `.github/workflows/testflight.yml` | TestFlight へ送る(手動実行) |

## ビルド

手元の Mac(Xcode 15.2)ではなく、GitHub Actions の Xcode 26 で行う。

1. Actions → **Build check** でコンパイルが通るのを見る
2. Actions → **TestFlight** → Run workflow

必要な Secrets は、なぞってラン(line-dash)と同じ3つ: `ASC_KEY_ID` / `ASC_ISSUER_ID` / `ASC_KEY_P8_BASE64`

## App Store Connect でやること

- アプリを新規登録(バンドル ID `com.koshin.tsukiichi`)
- アプリ内課金を1つ登録: **非消耗型**、製品 ID `com.koshin.tsukiichi.pro`。値段はここで決める(アプリは表示するだけ)
- プライバシーポリシー: https://koshinstudio.com/tsukiichi/privacy/
- サポート: https://koshinstudio.com/tsukiichi/contact/
- App のプライバシー: 「データを収集しない」

## 見た目の決まり

`design/DESIGN.md` にまとめてある。要点:

- 並べ方と部品は iOS の標準(ナビゲーション、フォーム、シート、切り替え)。文字は端末の書体
- 見せ場は2つ: 布張りのアルバムの表紙の色(6色)と、フィルムカメラの日付の焼き込み(7セグメントの DSEG7、OFL)
- オレンジは日付にだけ使う。ボタンには使わない
- 色は `design/palette.mjs` が Leonardo でコントラスト比から計算し、`App/Tsukiichi/Palette.swift` と Web 版の変数に書き出す
- アイコンは SF Symbols。絵文字は使わない
