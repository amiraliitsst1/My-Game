# منابع، مجوزها و اعتبارها

## دارایی‌های استفاده‌شده در بازی

| دارایی | منبع | مجوز | محل در پروژه |
|---|---|---|---|
| تکسچرهای آسفالت (Asphalt 06) | [Poly Haven – asphalt_06](https://polyhaven.com/a/asphalt_06) | CC0 1.0 | `assets/textures/asphalt_diff.jpg`, `asphalt_nor.jpg`, `asphalt_arm.jpg` |
| تکسچرهای چمن (Leafy Grass) | [Poly Haven – leafy_grass](https://polyhaven.com/a/leafy_grass) | CC0 1.0 | `assets/textures/grass_diff.jpg`, `grass_nor.jpg`, `grass_arm.jpg` |
| آسمان HDRI (Kloofendal 48d Partly Cloudy, Pure Sky) | [Poly Haven – kloofendal_48d_partly_cloudy_puresky](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) | CC0 1.0 | `assets/sky/kloofendal_48d_partly_cloudy_puresky_2k.hdr` |
| قلم فارسی وزیرمتن | [Vazirmatn](https://github.com/rastikerdar/vazirmatn) | SIL OFL 1.1 | `assets/fonts/Vazirmatn-*.ttf`, `assets/fonts/OFL.txt` |
| مدل‌های خودرو: `car1.glb` (بازیکن)، `car2.glb` و `car3.glb` (ترافیک) | مدل‌های خود کاربر (مالک پروژه) | مالکیت پروژه | `assets/cars/car1.glb`, `car2.glb`, `car3.glb` |
| درختان و بوته‌ها | ساخته‌شده با مولد اختصاصی این پروژه | مالکیت پروژه (آزاد) | `assets/models/trees_*.gltf`, `tools/gen_trees.py` |
| صدای موتور، لاستیک، تصادف، لایی و رابط | ساخته‌شده با سنتز دیجیتال در `tools/gen_audio.py` | مالکیت پروژه (آزاد) | `assets/audio/*.wav` |
| تکسچر برگ و ذرات افکت (گردوخاک، دود، جرقه) | ساخته‌شده با `tools/prep_textures.py` | مالکیت پروژه (آزاد) | `assets/textures/foliage*.png/jpg`, `assets/fx/*.png` |

Poly Haven دارایی‌هایش را تحت CC0 منتشر می‌کند؛ استفاده تجاری و تغییر آن آزاد است و نیازی به اجازه ندارد. فونت وزیرمتن تحت مجوز SIL Open Font License 1.1 است (متن مجوز در `assets/fonts/OFL.txt`).

## مدل‌های خودرو

سه مدل خودرو (`car1.glb`، `car2.glb` و `car3.glb`) را خود کاربر در پوشه `assets/cars/` قرار داده است. این فایل‌ها نسخه decompressed همان مدل‌های اصلی هستند تا Godot 4.3 بتواند آن‌ها را بخواند؛ هندسه، تکسچرها و متریال‌ها حفظ شده‌اند. هیچ مدل دیگری در بازی استفاده نمی‌شود و مدل‌های قدیمی پروژه حذف شده‌اند.

`scripts/car_model.gd` این سه مدل را بارگذاری می‌کند، اندازه و جهت آن‌ها را تنظیم می‌کند (جلوی خودرو رو به جلو، چرخ‌ها روی زمین)، تکسچرها و متریال‌های اصلی را نگه می‌دارد و چرخ‌ها را برای چرخش و فرمان‌پذیری آماده می‌کند. نوارهای کوچک چراغ ترمز و راهنما در عقب خودروها در همین اسکریپت ساخته می‌شوند.
