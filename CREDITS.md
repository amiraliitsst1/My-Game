# منابع، مجوزها و اعتبارها

## دارایی‌های استفاده‌شده در بازی

| دارایی | منبع | مجوز | محل در پروژه |
|---|---|---|---|
| تکسچرهای آسفالت (Asphalt 06) | [Poly Haven – asphalt_06](https://polyhaven.com/a/asphalt_06) | CC0 1.0 | `assets/textures/asphalt_diff.jpg`, `asphalt_nor.jpg`, `asphalt_arm.jpg` |
| تکسچرهای چمن (Leafy Grass) | [Poly Haven – leafy_grass](https://polyhaven.com/a/leafy_grass) | CC0 1.0 | `assets/textures/grass_diff.jpg`, `grass_nor.jpg`, `grass_arm.jpg` |
| آسمان HDRI (Kloofendal 48d Partly Cloudy, Pure Sky) | [Poly Haven – kloofendal_48d_partly_cloudy_puresky](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) | CC0 1.0 | `assets/sky/kloofendal_48d_partly_cloudy_puresky_2k.hdr` |
| قلم فارسی وزیرمتن | [Vazirmatn](https://github.com/rastikerdar/vazirmatn) | SIL OFL 1.1 | `assets/fonts/Vazirmatn-*.ttf`, `assets/fonts/OFL.txt` |
| مدل‌های خودرو (پژو ۴۰۵ + ۶ خودروی ترافیک) | ساخته‌شده با مولد اختصاصی این پروژه | مالکیت پروژه (آزاد) | `assets/models/*.gltf`, `tools/gen_cars.py` |
| درختان و بوته‌ها | ساخته‌شده با مولد اختصاصی این پروژه | مالکیت پروژه (آزاد) | `assets/models/trees_*.gltf`, `tools/gen_trees.py` |
| صدای موتور، لاستیک، تصادف، لایی و رابط | ساخته‌شده با سنتز دیجیتال در `tools/gen_audio.py` | مالکیت پروژه (آزاد) | `assets/audio/*.wav` |
| تکسچر برگ و ذرات افکت (گردوخاک، دود، جرقه) | ساخته‌شده با `tools/prep_textures.py` | مالکیت پروژه (آزاد) | `assets/textures/foliage*.png/jpg`, `assets/fx/*.png` |

Poly Haven دارایی‌هایش را تحت CC0 منتشر می‌کند؛ استفاده تجاری و تغییر آن آزاد است و نیازی به اجازه ندارد. فونت وزیرمتن تحت مجوز SIL Open Font License 1.1 است (متن مجوز در `assets/fonts/OFL.txt`).

## یادداشت درباره Sketchfab

طبق صورت پروژه، ابتدا مدل‌های Sketchfab بررسی شدند. با API عمومی Sketchfab جست‌وجو انجام شد و این گزینه‌های قابل دانلود برای پژو ۴۰۵ پیدا شدند (همه با مجوز CC Attribution):

| مدل | سازنده | UID | تعداد چهره |
|---|---|---|---|
| Peugeot 405 GLX 1987 | mpgs.studio | `3cecab982cd14218b5447f69cb0603fb` | ۳٬۹۰۹٬۳۸۲ |
| 1994 Peugeot 405 GLX (facelift) | Mehrdad995GTa | `b9b69099434c45bdb3265417dd720752` | ۲۴٬۵۱۵ |
| Peugeot 405 | DR1KING100K | `602dbd0634754339b47de7b1d18bf143` | ۷۵۹٬۷۷۵ |
| Peugeot 405 97' Sedan | rasamot | `477b9602c0ec4e7da418eedb844a85e8` | ۲۷٬۲۲۲ |

**دانلود از Sketchfab بدون ورود به حساب کاربری ممکن نیست.** نقطه پایانی دانلود Sketchfab بدون توکن احراز هویت پاسخ `401` می‌دهد و بیشتر مدل‌ها هم برای گوشی بسیار سنگین‌اند (میلیون‌ها چهره). به همین دلیل نسخه اولیه با مدل‌های سه‌بعدی اصیل و بهینه که با مولدهای `tools/gen_cars.py` و `tools/gen_trees.py` ساخته شده‌اند پیاده‌سازی شد؛ نقشه، درختان، گاردریل، تیرهای برق و خطوط جاده نیز در Godot ساخته می‌شوند.

### افزودن مدل Sketchfab در آینده

1. مدل را با حساب Sketchfab خود (مجوز CC Attribution یا CC0) دانلود کنید (قالب glTF یا FBX).
2. فایل را در `assets/models/` بگذارید و نام متریال بدنه را در مدل `paint` بگذارید (یا در `CarMaterials` نام آن را اضافه کنید).
3. مدل را در `scripts/player_car.gd` (پوشه `peugeot405.gltf`) یا در `scripts/traffic_manager.gd` جایگزین کنید. گره‌های چرخ با نام‌های `Wheel_FL`, `Wheel_FR`, `Wheel_RL`, `Wheel_RR` باید وجود داشته باشند.
4. نام سازنده و لینک مدل را در همین فایل به‌عنوان اعتبار (Attribution) اضافه کنید.
