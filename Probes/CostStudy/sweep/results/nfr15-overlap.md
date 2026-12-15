| PR | 34cc4cd (s) | 387be53 (s) | Test processes | Per process (s) | Tier 2 ÷ cold build + test, before | after |
|---|---|---|---|---|---|---|
| simonbs/TextDiffing#2 | 52.3 | 49.4 | 2 | -1.5 | 3.42× | 3.23× |
| searlsco/splint#32 | 1032.2 | 54.5 | 2 | -488.8 | 90.54× | 4.78× |
| elegantchaos/ChaosTesting#1 | 32.5 | 41.9 | 2 | 4.7 | 2.75× | 3.55× |
| drewmccormack/Forked#20 | 135.5 | 192.9 | 10 | 5.7 | 2.98× | 4.24× |
| sonmbol/KMPObservableBridge#22 | 125.9 | 154.5 | 6 | 4.8 | 3.13× | 3.84× |
| brightdigit/SwiftTube#14 | 76.5 | 77.4 | 2 | 0.4 | 2.31× | 2.34× |
| MountebankSwift/MountebankSwift#90 | 119.1 | 121.9 | 2 | 1.4 | 2.65× | 2.71× |
| wickwirew/PureSQL#9 | 132.1 | 133.4 | 4 | 0.3 | 2.52× | 2.54× |
| hummingbird-project/swift-mustache#85 | 65.8 | 110.7 | 10 | 4.5 | 4.67× | 7.85× |
| gaelic-ghost/MaxVol#2 | 103.9 | 133.6 | 6 | 5.0 | 3.37× | 4.34× |
| rryam/MusadoraKit#70 | 52.2 | 67.2 | 2 | 7.5 | 2.52× | 3.25× |
| GraphQLSwift/DataLoader#37 | 100.5 | 123.5 | 6 | 3.8 | 3.22× | 3.96× |
| navanchauhan/swift-chess-neo#7 | 57.4 | 76.0 | 4 | 4.7 | 4.35× | 5.76× |
| CombineCommunity/CombineExt#168 | 93.2 | 113.9 | 6 | 3.4 | 4.50× | 5.50× |

Without splint (n = 13): per process median 4.5 s; tier 2 ÷ cold build + test before: median 3.13×, p90 4.50×, 6 within 3×, 0 above 5×; after: median 3.84×, p90 5.76×, 3 within 3×, 3 above 5×.

The NFR-15 sample with the 14 later readings (n = 27): median 3.25×, p90 5.76×, 10 within 3×, 5 above 5×.
