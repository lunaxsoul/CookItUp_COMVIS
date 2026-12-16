# Food Classifier App

Aplikasi Flutter untuk mengidentifikasi makanan dari foto menggunakan model
machine learning on-device (MobileNetV4 yang dilatih sendiri, diekspor ke ONNX
dan dijalankan lewat ONNX Runtime), dilengkapi halaman detail hasil prediksi
dengan resep dan estimasi nutrisi dari database resep lokal (2.164 resep,
fokus masakan Indonesia).

## Fitur

- **Pengambilan gambar** — foto langsung dari kamera atau pilih dari galeri
  (`image_picker`), lalu dipotong (`image_cropper`) sebelum dianalisis.
- **Klasifikasi ML on-device** — model `model.onnx` (MobileNetV4, 21 kelas
  makanan) dijalankan lewat package `onnxruntime`. Inferensi berjalan lewat
  `runAsync` (isolate terpisah) dan proses decode/crop/resize gambar berjalan
  lewat `compute()`, sehingga UI tidak freeze. Tidak butuh internet.
- **Halaman prediksi** — menampilkan foto, nama makanan hasil deteksi,
  confidence score, estimasi nutrisi, serta bahan & langkah masak dari
  database resep lokal (`assets/data/local_recipes.json`) berdasarkan nama
  makanan hasil inferensi. Tidak butuh internet untuk data resep.
- **Estimasi nutrisi** — kalori, protein, karbohidrat, lemak, serat, gula,
  natrium, dan kolesterol per porsi. Nilainya ESTIMASI (berbasis aturan
  per jenis masakan), bukan data terukur. Lihat `NUTRITION_DATA.md`.
- **Riwayat scan** — setiap scan disimpan lokal (`shared_preferences`) untuk
  layar History, Nutrition, dan Profile (total harian, goals, streak).

## Struktur proyek

```
lib/
  main.dart                     # entry point + loading model
  models/
    food_prediction.dart        # hasil inferensi (label, confidence, image)
    meal.dart                   # model resep + Nutrition (estimasi per porsi)
  services/
    image_preprocessor.dart     # decode + center-crop + resize -> Float32 NCHW 3x256x256
    classifier_service.dart     # load model ONNX & jalankan inferensi (+ softmax)
    local_recipe_service.dart   # cari resep & nutrisi dari asset lokal (+ alias label)
    scan_history_service.dart   # simpan scan, total harian, streak, goals
    mealdb_service.dart         # (lama, tidak dipakai lagi) MealDB search API
  screens/
    home_screen.dart            # ambil/pilih/crop gambar (Kriteria 1)
    result_screen.dart          # halaman prediksi (Kriteria 3)
    nutrition_detail_screen.dart # detail nutrisi & bahan
    recipe_screen.dart          # ide resep & resep lengkap
assets/
  data/local_recipes.json       # 2.164 resep + estimasi nutrisi per resep
  data/label_nutrition.json     # estimasi nutrisi per label (untuk label tanpa resep)
  models/model.onnx             # model ONNX MobileNetV4 (~34MB)
  models/labels.json            # 21 label kelas (urutan = index output model)
  images/satay.jpg              # sampel gambar makanan untuk uji manual
```

## Cara menjalankan

1. **Install dependencies**:
   ```bash
   flutter pub get
   ```

2. **Jalankan aplikasi**:
   ```bash
   flutter run
   ```

Setelah mengganti model atau menambah asset baru, jalankan ulang app dari awal
(bukan hot reload).

## Tentang model ML

Model dilatih sendiri (fine-tuning MobileNetV4) pada dataset gabungan
`merged_dataset` dan diekspor ke format ONNX.

- Input: `image`, `float32 [batch, 3, 256, 256]` — format NCHW, urutan
  channel RGB. Piksel dinormalisasi dengan `(piksel / 255 - mean) / std`
  (mean/std ImageNet; harus sama dengan transform evaluasi saat training).
- Output: `logits`, `float32 [batch, 21]` — logits mentah. Aplikasi menerapkan
  softmax untuk mendapatkan confidence per kelas.
- `assets/models/labels.json` berisi 21 label dengan urutan yang sejajar (1:1)
  dengan index output model.

### Praproses gambar

1. Decode gambar dan terapkan rotasi EXIF.
2. Center-crop ke persegi (agar makanan tidak terdistorsi).
3. Resize ke 256×256.
4. Ubah ke tensor NCHW float32 dan normalisasi.

Praproses ini harus identik dengan praproses saat training. Jika model diganti
atau dilatih ulang, perbarui `image_preprocessor.dart` (ukuran, mean/std) dan
`labels.json` bersamaan dengan `model.onnx`.

### Dataset & kelas

Dataset terbagi `train` / `valid` / `test` dengan 21 kelas yang sama di ketiganya
(total 6.773 gambar: train 4.741, valid 1.022, test 1.010).

| Kelompok | Kelas |
|---|---|
| Masakan Padang | Ayam Pop, Daging Rendang, Dendeng Batokok, Gulai Ikan, Gulai Tambusu, Gulai Tunjang, Nasi Padang, Rendang, Telur Balado |
| Masakan Indonesia lain | Ayam Goreng, Gado-Gado, Ikan Goreng, Mie Goreng, Nasi Goreng, Rawon, Sate, Soto, Telur Dadar |
| Makanan umum | Burger, French Fries, Pizza |

Jumlah gambar per kelas tidak seimbang (kelas Padang tertentu seperti Gulai
Tambusu dan Dendeng Batokok jauh lebih sedikit dibanding Nasi Goreng dan
Pizza). Perhatikan akurasi per kelas, bukan hanya akurasi total.

### Hasil evaluasi

> TODO: isi dengan hasil evaluasi di test set (akurasi total, akurasi per
> kelas, confusion matrix) dari notebook training.

### Batasan

- Model hanya mengenali 21 kelas. Foto non-makanan atau makanan di luar 21
  kelas tetap akan diberi salah satu label, dengan confidence yang bisa saja
  tinggi.
- Kelas yang mirip (mis. `Rendang` vs `Daging Rendang`, dan ketiga jenis
  `Gulai`) lebih mudah tertukar.

## Data resep & nutrisi

- Resep: dikumpulkan dari Cookpad Indonesia + resep kurasi manual
  (lihat `RECIPE_DATABASE_MIGRATION.md`).
- Nutrisi: estimasi per porsi, belum bersumber data resmi. Versi bersumber
  (USDA FoodData Central + TKPI) sedang disiapkan untuk paper. Detail di
  `NUTRITION_DATA.md`.
- Nama label dari model dicocokkan ke database resep lewat
  `local_recipe_service.dart` (termasuk alias). Jika suatu label tidak punya
  resep lokal, halaman prediksi tetap menampilkan hasil deteksi & confidence,
  hanya bagian resep yang menampilkan pesan "tidak ditemukan", dan nutrisi
  ditampilkan "-" bila tidak ada estimasi.
