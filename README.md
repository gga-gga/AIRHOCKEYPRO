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
| `Game/GameTableView.swift` | 対戦画面の背景・台・ゴール（コードで描画） |
| `Game/GameHUD.swift` | 得点（7 セグメント表示）・名前・中断ボタン |
| `Game/GameView.swift` | GameView（マレット・パックの描画・マルチタッチ） |
| `Game/GameEngine.swift` | GameView（移動・当たり判定・ゴール判定） |
| `Game/CPUPlayer.swift` | CPU 対戦の思考（Android 版にはない新機能） |
| `Screens/ResultView.swift` | ResultActivity |
| `Screens/HistoryView.swift` | HistoryActivity / HistoryAdapter |
| `Common/HistoryStore.swift` | HistoryManager（UserDefaults に直近 5 試合） |
| `Common/SoundPlayer.swift` | SoundPool |

対戦画面は画像を使わずコードで描いています。デザインカンプと同じ 900×1300 の「盤面座標」で
計算・描画し、縦横比を保ったまま画面に収まるよう拡大縮小します（余白には背景の文字柄が広がる）。
速さや大きさは Android 版の値にフィールドの大きさの比（`Board.unit`）を掛けて使っています。
タイトル・結果・履歴画面は従来どおり背景画像（800×1280）を使います。

## 操作
Android 版と同じく、各プレイヤーは自陣で **2 本指** を置いてマレットを操作します
（2 本指の中点に移動、指の間隔でマレットの大きさが変わる）。
1 本指でも動かしたい場合は `GameEngine.requiresTwoFingers` を `false` にしてください。

## CPU 対戦
タイトル画面で「CPU対戦」を選ぶと、上側（赤）を CPU が操作し、人は下側（青）で遊びます。
強さは「かんたん／ふつう／むずかしい」の 3 段階で、`CPUDifficulty` の値
（マレットの移動の速さ・反応の遅れ・狙いのぶれ・行き先の読みのずれ・大きさの使い分け）で調整できます。
CPU は守るときはマレットを大きく、打ちにいくときは小さくして速いシュートを打ちます。

## ルールと演出
タイトル画面の「ルール」で、5・7・10 点先取か 2 分間の時間制かを選べます。
先取点の試合では「デュースあり」にすると、あと 1 点同士（10 点先取なら 9 対 9）から 2 点差がつくまで続きます。
得点の赤と青の間に、先取点の試合なら何点先取か（POINT）、時間制なら残り時間（COUNTDOWN）が出ます。
時間制で時間切れのとき同点なら延長戦（OVERTIME・次の 1 点で勝ち）になります。

試合は「3・2・1 → GO!」のカウントダウンのあとに始まります。数字の間はマレットだけ動かせて、
パックを受ける側に矢印が出ます。パックは GO! で中央に現れ、GO! の文字が消えてから（0.8 秒後）送り出されます。

ゴールが決まると、決めた側の色で盤面が光り、入ったゴールから輪が広がって「GOAL!」の帯が出ます。
そのあとゴール直前の 0.9 秒をスロー再生します（決めた側の色の枠と、端に REPLAY と進み具合のバー。画面をタップで飛ばせます）。
延長戦（OVERTIME）と TIME UP も同じ帯で知らせます。演出はすべて一時停止中は止まります。
速いパックには打った側の色の軌跡が付き、小さいマレットでの速いショットとゴールでは盤面が揺れます。

## Android 版からの変更点
- 60/120Hz の画面でも速さが変わらないよう、ロジックは 1/60 秒刻みで進行
- 高速なパックがマレットをすり抜けないよう、移動を分割して当たり判定
- マレットに当たったパックはマレットの外側へ押し出す（効果音の連打を防止）
- ポーズからの再開でパックが中央に戻ってしまう問題を修正（ボタン名も Resume に）
- アプリがバックグラウンドに回ったら自動で一時停止
- 対戦履歴は新しい順に表示
