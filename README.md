# AIR HOCKEY PRO（iPad 版）

Android 版（`app/src/main`）を SwiftUI + UIKit で iPad 向けに作り直した Xcode プロジェクトです。

## 開き方
1. このフォルダ（`iOS/`）を Mac にコピー
2. `AirHockeyPro.xcodeproj` を Xcode 16 以降で開く
3. TARGETS > AirHockeyPro > Signing & Capabilities で Team を選び、
   Bundle Identifier（`com.example.airhockeypro`）を自分のものに変更
4. iPad（実機またはシミュレータ）を選んで Run

対応: iPadOS 17 以降 / iPad 専用 / 縦画面固定

## 構成
| ファイル | Android 版での対応 |
| --- | --- |
| `App/ContentView.swift` | 画面遷移（Intent） |
| `Screens/MenuView.swift` | MainActivity |
| `Game/GameScreen.swift` | GameActivity・ポーズダイアログ |
| `Game/GameView.swift` | GameView（描画・マルチタッチ） |
| `Game/GameEngine.swift` | GameView（移動・当たり判定・ゴール判定） |
| `Screens/ResultView.swift` | ResultActivity |
| `Screens/HistoryView.swift` | HistoryActivity / HistoryAdapter |
| `Common/HistoryStore.swift` | HistoryManager（UserDefaults に直近 5 試合） |
| `Common/SoundPlayer.swift` | SoundPool |

座標は背景画像（800×1280）基準の「盤面座標」で計算し、画面サイズに合わせて拡大縮小します。
Android 版のピクセル値（1600×2560 端末向け）の 1/2 が盤面座標です。

## 操作
Android 版と同じく、各プレイヤーは自陣で **2 本指** を置いてマレットを操作します
（2 本指の中点に移動、指の間隔でマレットの大きさが変わる）。
1 本指でも動かしたい場合は `GameEngine.requiresTwoFingers` を `false` にしてください。

## Android 版からの変更点
- 60/120Hz の画面でも速さが変わらないよう、ロジックは 1/60 秒刻みで進行
- 高速なパックがマレットをすり抜けないよう、移動を分割して当たり判定
- マレットに当たったパックはマレットの外側へ押し出す（効果音の連打を防止）
- ポーズからの再開でパックが中央に戻ってしまう問題を修正（ボタン名も Resume に）
- アプリがバックグラウンドに回ったら自動で一時停止
- 対戦履歴は新しい順に表示
