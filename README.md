# 📱 Local Photo & Video Batch Compressor | 全能無損日期相片影片壓縮器

A 100% local, ad-free, unlimited iOS photo and video batch compressor & storage manager built with SwiftUI. Ready to compile via GitHub Actions for **SideStore / LiveContainer / TrollStore**.

專為 iOS 設計嘅純本地離線相片與影片批量壓縮及空間管理工具，無廣告、無次數或數量限制。

---

## ✨ Key Features | 核心功能

* **🔒 100% Date & GPS Lock | 鎖死原始日期與 GPS 位置**
  * Preserves original `creationDate`, GPS coordinates, and EXIF metadata. Forces original dates onto **web images & screenshots without EXIF**.
  * 完整保留拍攝日期、GPS 位置及 EXIF，連無相機資料嘅 Safari 網圖與截圖都能 100% 鎖死原本舊日期。
* **📦 Export Originals to Files App | 原檔搬移至「檔案」App 備份**
  * Automatically exports original files (preserving `IMG_XXXX` filenames & dates) into `Files App -> Originals_Backup` before removing them from Photos, making PC/Mac/AirDrop transfer effortless.
  * 支援將原檔無損匯出至「檔案」App 獨立資料夾（完整保留原檔名與日期）再從相簿移除，方便隨時過落電腦或另一部手機。
* **🎬 8K–144p Video & Custom Bitrate (Mbps) | 全解像度影片與自訂碼率**
  * Supports **8K down to 144p**, **HEVC / H.264**, anti-upscale protection, and **custom target bitrate (Mbps)** (e.g., keep 4K resolution at 10 Mbps).
  * 支援 8K 至 144p、防放大保護，並可自訂目標碼率（Mbps），保留高解像度同時大幅縮減體積。
* **📸 Live Photo to Static & Split Compare | 原況轉靜態與畫質對比**
  * Convert Live Photos into static photos to reclaim double storage, and preview before/after quality & file size with a split slider.
  * 支援將原況相片（Live Photo）轉為靜態相片釋放雙倍空間，並內置壓縮前後分屏畫質與容量對比預覽。
* **🔍 Size Threshold Filter & Drag-to-Select | 大細門檻過濾與滑動多選**
  * Filter by minimum file size (`> 2MB`, `> 5MB`, `> 50MB`), iOS Smart Albums, custom albums, formats, and swipe to batch select with edge auto-scrolling.
  * 支援檔案大細門檻過濾、系統智慧相簿篩選及邊緣自動捲動滑動多選。
