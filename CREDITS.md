# منابع، مجوزها و اعتبارها

## دارایی‌های استفاده‌شده در بازی

| دارایی | منبع | مجوز | محل در پروژه |
|---|---|---|---|
| تکسچرهای آسفالت (Asphalt 06) | [Poly Haven – asphalt_06](https://polyhaven.com/a/asphalt_06) | CC0 1.0 | `assets/textures/asphalt_diff.jpg`, `asphalt_nor.jpg`, `asphalt_arm.jpg` |
| تکسچرهای چمن (Leafy Grass) | [Poly Haven – leafy_grass](https://polyhaven.com/a/leafy_grass) | CC0 1.0 | `assets/textures/grass_diff.jpg`, `grass_nor.jpg`, `grass_arm.jpg` |
| آسمان HDRI (Kloofendal 48d Partly Cloudy, Pure Sky) | [Poly Haven – kloofendal_48d_partly_cloudy_puresky](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) | CC0 1.0 | `assets/sky/kloofendal_48d_partly_cloudy_puresky_2k.hdr` |
| قلم فارسی وزیرمتن | [Vazirmatn](https://github.com/rastikerdar/vazirmatn) | SIL OFL 1.1 | `assets/fonts/Vazirmatn-*.ttf`, `assets/fonts/OFL.txt` |
| مدل‌های خودرو: `car1.glb` (بازیکن)، `car2.glb` و `car3.glb` (ترافیک) | مدل‌های خود کاربر (مالک پروژه) | مالکیت پروژه | `assets/cars/car1.glb`, `car2.glb`, `car3.glb` |
| مدل جاده: `highway-straight-section.glb` | «Highway Straight Section» اثر [vinish.dev](https://vinish.dev/free-3d-models/) | CC BY 4.0 | `assets/cars/highway-straight-section.glb` |
| مدل درختان: `oak-trees.glb` | «oak trees» اثر [DJMaesen](https://sketchfab.com/bumstrum) در Sketchfab | CC BY 4.0 | `assets/cars/oak-trees.glb` |
| بوته‌ها، چمن و گل‌ها (مش و کارت‌های گیاه) | ساخته‌شده در کد بازی و ابزار اختصاصی این پروژه | مالکیت پروژه (آزاد) | `scripts/highway.gd`, `assets/textures/grass_tuft.png`, `weed_tuft.png`, `tools/gen_meadow_textures.py` |
| درختان قدیمی پروژه | ساخته‌شده با مولد اختصاصی این پروژه (دیگر در بازی استفاده نمی‌شود) | مالکیت پروژه (آزاد) | `assets/models/trees_*.gltf`, `tools/gen_trees.py` |
| صدای موتور، لاستیک، تصادف، لایی و رابط | ساخته‌شده با سنتز دیجیتال در `tools/gen_audio.py` | مالکیت پروژه (آزاد) | `assets/audio/*.wav` |
| تکسچر برگ و ذرات افکت (گردوخاک، دود، جرقه) | ساخته‌شده با `tools/prep_textures.py` | مالکیت پروژه (آزاد) | `assets/textures/foliage*.png/jpg`, `assets/fx/*.png` |

Poly Haven دارایی‌هایش را تحت CC0 منتشر می‌کند؛ استفاده تجاری و تغییر آن آزاد است و نیازی به اجازه ندارد. فونت وزیرمتن تحت مجوز SIL Open Font License 1.1 است (متن مجوز در `assets/fonts/OFL.txt`).

## مدل‌های خودرو

سه مدل خودرو (`car1.glb`، `car2.glb` و `car3.glb`) را خود کاربر در پوشه `assets/cars/` قرار داده است. این فایل‌ها نسخه decompressed همان مدل‌های اصلی هستند تا Godot 4.3 بتواند آن‌ها را بخواند؛ هندسه، تکسچرها و متریال‌ها حفظ شده‌اند. هیچ مدل دیگری در بازی استفاده نمی‌شود و مدل‌های قدیمی پروژه حذف شده‌اند.

`scripts/car_model.gd` این سه مدل را بارگذاری می‌کند، اندازه و جهت آن‌ها را تنظیم می‌کند (جلوی خودرو رو به جلو، چرخ‌ها روی زمین)، تکسچرها و متریال‌های اصلی را نگه می‌دارد و چرخ‌ها را برای چرخش و فرمان‌پذیری آماده می‌کند. نوارهای کوچک چراغ ترمز و راهنما در عقب خودروها در همین اسکریپت ساخته می‌شوند.

## مدل جاده و درختان

دو فایل `assets/cars/highway-straight-section.glb` (جاده مستقیم ۲۴ متری چهارلاین) و `assets/cars/oak-trees.glb` (درخت بلوط) را کاربر در مخزن قرار داده است. مجوز هر دو CC BY 4.0 است؛ اعتبار و نشانی منبع در بالا و در توضیحات خود فایل GLB آمده است. تکسچرهای استخراج‌شده این دو مدل (`highway-straight-section_*.jpg` و `oak-trees_*.webp`) را Godot هنگام واردسازی در همان پوشه `assets/cars/` می‌سازد.

`scripts/highway.gd` هنگام ساخت مش جاده، سطوح مانع بتنی وسط و گاردریل/بازتاب‌دهنده‌های کناره‌ها را حذف می‌کند و آسفالت، خط‌کشی‌ها، سنگ‌فرش و کانال‌های لبه را با متریال‌های اصلی مدل نگه می‌دارد. درختان با همان مدل `oak-trees.glb` و با `MultiMesh` تکثیر می‌شوند. مش بوته‌ها و کارت‌های چمن و گل در کد ساخته می‌شوند.
