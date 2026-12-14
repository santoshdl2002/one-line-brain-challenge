# One Line – Brain Challenge

Connect every dot in one continuous stroke. Flutter (Android-first, offline-first) + Django REST backend.

## Backend (`backend/`)
```bash
cd backend && pip install -r requirements.txt
python manage.py migrate
python manage.py load_levels          # imports the 5,000 validated levels
python manage.py createsuperuser      # optional, for /admin
python manage.py runserver 0.0.0.0:8000
python manage.py test
```
Regenerate the catalogue (also updates the Flutter asset):
`python manage.py generate_levels --copy-to ../app/assets/levels/levels_v1.json`

SQLite by default; set `DATABASE_URL=postgres://...`, `DJANGO_SECRET_KEY`, `DJANGO_DEBUG=0` for production.

## App (`app/`)
```bash
cd app && flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
```
Modes: Classic (5 worlds / 5,000 levels, offline), Daily Challenge (online, offline practice fallback), Time Attack, Endless.

## Not yet done
Google sign-in, Play billing verification, ads, sound, bundled fonts, launcher icon. One engine unit test (`app/test/engine_test.dart`) currently fails and needs a fix.
