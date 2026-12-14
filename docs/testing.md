# Локальные проверки FFIDO

Команды выполняются из корня монорепозитория. Зависимости клиента устанавливаются из `apps/frontend`; существующие версии не обновляются через `pub upgrade`.

## Safe signed node transition: локальная проверка schema, 19.11.2026

`build/update-venv/bin/python -m unittest discover -s scripts/release -p test_schema_compatibility.py -v`
прошёл на фактическом `build/backend/apps/backend/fidoback`: новая schema 12,
миграции отдельных пустых fixtures 9/10/11 → 12, повторное открытие 12 и отказ
для 13. Каждое SQLite-соединение закрывается до замены тестового файла, WAL не
переносится между fixtures. Release metadata уже объявляет диапазон 9–12;
опубликованные manifests не менялись.

`test_docker.py` отдельно проверяет отказ для schema 12 / manifest max 11 до
записи override и допуск max 12. Эти результаты не означают production-переход
или успешную сквозную репетицию пары; её результат фиксируется отдельно.

Сквозная Linux-репетиция пары завершена: переход на подписанную QA-цель,
прерывание между запусками, полный restore и запрет старого snapshot после admission.
Итоговые проверки: updater 107, release 107, node backup 16, focused Linux 74,
mailbox restore 20 на каждой ОС, backend/HPT 564 без skips; format/clang-tidy прошли.
Команды, состав стенда, дополнительные проверки UID 1000 и ограничения среды:
[отчёт 19.11.2026](deployment/amster2-miniapp/signed-transition-validation-20261119.md).
Рабочий amster2 не изменялся, production-релиз не публиковался.

## Исправление отображения JAM-сообщений, 15 октября 2026

CR/CRLF преобразуются в LF только в API-представлении; исходные JAM-тексты и writer не переписываются. При отсутствии OADDRESS адрес отправителя извлекается из корректного FTN MSGID; явный OADDRESS имеет приоритет. REPLY не интерпретируется как адрес получателя. Это также позволяет отвечать на старые эхосообщения без OADDRESS. Непредставленный адрес в UI обозначается явно, без пустых угловых скобок. Полный текст сохраняет абзацы, цитаты и отступы и отображается контрастным моноширинным шрифтом; список использует ограниченное превью.

Проверены 191 backend-тест (включая установленный HPT), 191 тест под ASan/UBSan, 124 Flutter-теста, flutter analyze и clang-tidy/format двух изменённых C++-файлов. macOS release пересобран. На тестовой копии nino.046.local нативный gRPC подтвердил многострочное тело и адрес отправителя из MSGID. Рабочие JAM-файлы сверены с manifest и не изменены. Предыдущие показатели покрытия ниже относятся к миграции 12 октября; для этого исправления покрытие повторно не измерялось.

## Текущее состояние итоговых проверок

После завершения миграции 12 октября backend содержал 189 CTest-тестов, Flutter — 123 теста. Исторические результаты и исправленные сбои ниже относятся к отдельным этапам реализации.

| Проверка | macOS | Linux (`amster2`, изолированный контейнер) |
|---|---|---|
| Обычная сборка и 189 CTest-тестов | Пройдены | Пройдены, GCC 14 |
| ASan/UBSan с инструментированными protobuf/gRPC/Abseil | Пройдены, 189 тестов | Пройдены с Clang 19: полный CTest и отдельно HPT/права от UID 1000 |
| TSan с инструментированными protobuf/gRPC/Abseil | Пройдены, 189 тестов | Пройдены, 189 тестов; проверки HPT и прав дополнительно пройдены от UID 1000 |
| HPT и общая координационная блокировка | Пройдены на временных базах | Пройдены на временных базах |

На Linux также прошли десять повторов 36 конкурентных/сигнальных/recovery-тестов и 25 повторов трёх регрессий жизненного цикла gRPC. TSan не использует подавления обнаруженных гонок. Для Linux ASan/UBSan используется Clang 19: GCC 14 не смог собрать инструментированную Abseil из-за ошибки constexpr; подробности ниже.

Итоговое покрытие: backend — 93,59% строк и 85,27% ветвей; критические JAM/auth/idempotence/recovery-компоненты — 96,11% строк и 90,03% ветвей; Flutter — 90,92% строк. Пороговые проверки пройдены. `./build.sh check`, native TLS RPC и браузерный gRPC-Web через Envoy с реальным HPT пройдены.

Release-сборки Web, macOS и Android пройдены. iOS не собран из-за отсутствующего SDK требуемой версии; Flutter desktop для Windows и Linux в доступной среде не проверен. Ручные проверки интерфейса установленных приложений на устройствах не выполнялись. Эти ограничения не следует считать пройденными проверками.

## Сохранение адреса получателя и персональные экраны, 16 октября 2026

SMAPI при перезаписи эхописьма может удалить DADDRESS/OADDRESS. Если DADDRESS отсутствует, backend читает адрес из исходного `header_append` **committed** операции SQLite по точному совпадению conference/generation/message_number/FTN MsgID. Адрес из текущего JAM имеет приоритет. Чтение не переписывает JAM и не выводит адрес из REPLY или текущего профиля. Существующие v4 журналы поддерживаются без миграции. Поэтому SQLite operations нужно сохранять вместе с копиями баз. После pack/перенумерации или замены файлов совпадение может отсутствовать: резервный адрес не переносится на новую идентичность автоматически.

В клиенте кнопки закладок доступны в карточках конференций и в разделе закладок; ошибка сохраняет прежнее состояние. История/закладки загружаются при открытии вкладки, список и счётчики обновляются при возврате из чтения с сохранением поиска. Регрессии покрыты `acceptance_regressions_test.dart`, ServicesTest и реальным HPT process-test с `FFIDO_TEST_HPT` (только временные базы). Проверка исправленной сборки: 194/194 backend с HPT, 194/194 ASan/UBSan, 131/131 Flutter, analyze/format/clang-tidy и macOS release; целевой ручной повтор и доказательства — в [manual-test-results.md](manual-test-results.md).

## Backend

```sh
cmake -S . -B build/backend -DCMAKE_BUILD_TYPE=Debug
cmake --build build/backend --parallel 4
ctest --test-dir build/backend --output-on-failure
ctest --test-dir build/backend --parallel 4 --repeat until-fail:10 --output-on-failure
```

Временные JAM/SQLite/config-файлы каждого теста располагаются в отдельном `mkdtemp`-каталоге и удаляются после теста. Тесты не обращаются к реальным FTN-базам.

Для ASan и UBSan:

```sh
JOBS=4 scripts/build_sanitizer_dependencies.sh asan-ubsan
SANITIZER_DEPENDENCIES_PREFIX="$PWD/build/asan-ubsan-dependencies/prefix" ./build.sh asan-ubsan
```

Для TSan:

```sh
JOBS=4 scripts/build_sanitizer_dependencies.sh tsan
SANITIZER_DEPENDENCIES_PREFIX="$PWD/build/tsan-dependencies/prefix" ./build.sh tsan
```

Основная библиотека, сервер и тесты используют одинаковые флаги инструментирования. ASan/UBSan и TSan требуют разных build-directory; одновременное включение запрещено при configure. Поддерживаются Clang/GCC; другие компиляторы с этими опциями отклоняются явно.

## Покрытие

Backend использует Clang source-based coverage. Нужны соответствующие компилятору `llvm-profdata` и `llvm-cov`; для AppleClang скрипт выбирает инструменты Xcode через `xcrun`, для другого Clang сначала ищет рядом с компилятором.

```sh
cmake -S . -B build/backend-coverage -DCMAKE_BUILD_TYPE=Debug -DFIDOBACK_ENABLE_COVERAGE=ON
cmake --build build/backend-coverage --parallel 4
python3 scripts/backend_coverage.py
python3 scripts/frontend_coverage.py
```

Backend-скрипт принимает `--build-dir`, запускает CTest, очищает только предыдущие raw-профили своего отчёта и создаёт `coverage/backend.json`, `backend.txt`, `html/`, `unmeasured.txt` внутри build-directory. В отчёт входят mappings тестового executable и сервера: невызванный сервисный код учитывается с нулевым покрытием. Учитываются только `apps/backend/src` и `include`, без tests/third_party/tmp/системных заголовков. Заголовки только с декларациями могут отсутствовать в mapping; они перечисляются отдельно, без искусственного процента.

Frontend-скрипт запускает `flutter test --no-pub --coverage` из `apps/frontend` и создаёт `coverage/summary.json`. Учитывается собственный `lib/`, исключаются generated protobuf-файлы. Отсутствующие mappings перечисляются как unmeasured, а не считаются пройденными. Оба отчёта — локальные сборочные файлы, в Git их не добавлять.

## Baseline до миграции API, 12 октября 2026

Среда: macOS, AppleClang 21, Flutter 3.41.6/Dart 3.11.4. Обычная, ASan/UBSan и TSan сборки прошли по 55 тестов; обычный набор также прошёл десять параллельных повторов. Flutter: 139 тестов.

| Компонент | Строки | Ветви |
|---|---:|---:|
| Backend | 833/2446 — 34,06% | 160/526 — 30,42% |
| Flutter | 572/954 — 59,96% | Flutter LCOV не измеряет ветви |

Backend: нулевое покрытие `main.cpp`, `http/router.cpp`, `service/{conference_service,message_service}.cpp`, `domain/{bookmark,pagination,profile}.cpp`, `include/SquishMessageBase.h`. JAM: 57,29% строк; SQLite: 76,24%. Flutter: `pages/message_screen.dart`, `repositories/message_repository.dart`, `models/api_response.dart` не покрыты; `lib/conference_repository.dart` — старый репозиторий с mock-данными, отсутствует в coverage mapping; его строки не входят в измеренный знаменатель Flutter.

Это baseline существующих тестов, а не доказательство безопасности многопользовательского режима. На этапе baseline HPT-конкуренция, сбои многофайловой записи, Linux и новые gRPC/gRPC-Web не проверялись; последующие результаты приведены ниже. После расширения тестов отчёты и матрица проверок должны быть обновлены.

При полном warnings-check выявляются существовавшие предупреждения: неиспользуемые `NowIso8601`/`user_id`, игнорирование `nodiscard` в SQLite-тестах; также остаётся CMake CMP0135 при загрузке SQLite. Они не подавлены флагами.

## Подготовленные зависимости gRPC

`cmake/deps.cmake` сохраняет прежние FetchContent-версии и требует экспортированные CMake targets для gRPC 1.84.0 и protobuf 36.2.0. `protoc` этой поставки сообщает `libprotoc 36.2`. Пути к Cellar не прописываются; нестандартный префикс задаётся через CMAKE_PREFIX_PATH. Отсутствующая или другая версия приводит к явной ошибке configure.

Dart-генератор изолирован в `tools/proto`, зафиксирован как protoc_plugin 25.1.0 вместе с lock-файлом. Подготовка:

```sh
cd tools/proto
dart pub get
```

`tools/proto/protoc-gen-dart` можно передать protoc через `--plugin=protoc-gen-dart=...`. Совместимый набор для будущего клиента: grpc 5.1.0 и protobuf 6.1.0. Генерация маленького RPC, его C++ линковка и Dart protobuf round-trip проверены на macOS. На Linux также проверены генерация, C++ линковка и настоящий localhost Echo RPC с русским текстом. FFIDO-контракт включён в общую сборку; контрактные тесты и воспроизводимая генерация описаны ниже.


## Linux через ssh amster2, 12 октября 2026

Проверка выполняется в отдельном временном контейнере Debian 13, GCC 14.2.0/CMake 3.31.6 на x86_64. В контейнер передаются только исходники и тестовые зависимости; реальные FTN/SQLite/config.json не используются. Системные пакеты хоста и работающие службы не изменяются. Это окружение проверки, Docker не является частью сборки или поставки FFIDO.

Для ускорения использованы Linux-пакеты Homebrew gRPC 1.84.0/protobuf 36.2 с проверкой опубликованных SHA-256. CMake получает префиксы окружения через CMAKE_PREFIX_PATH; исходники FFIDO не содержат Cellar-путей. Исполняемые файлы пакетов адаптированы к системному ELF loader внутри временного контейнера. Изначальная сборка этих зависимостей из исходников остановлена после успешной проверки готового набора.

Пройдено: корневые configure/build; 55 CTest, десять повторов каждого теста с parallel 4; generated C++ RPC с настоящим localhost client/server вызовом и Unicode. Логи сохранены локально в build/linux-reports/. Дополнительно GCC выявил существовавшую проверку порта >65535 после сужения к uint16_t в AppConfig.cpp; на этом этапе она ещё не была исправлена; текущая реализация проверяет диапазон до сужения.

Sanitizer-проверки и совместимость SMAPI locks подтверждены ниже. На этом историческом этапе конкурентная запись backend/HPT и crash recovery ещё не проверялись; текущие результаты приведены ниже.

## Генерация общего контракта

Источник — contracts/ffido/v1/ffido.proto; ffido_contracts генерирует C++ и descriptor в build-directory. Смена proto запускает генерацию и пересборку потребителей, проверено изменением mtime и повторной сборкой. Dart-файлы находятся в apps/frontend/lib/api/generated; Empty/Timestamp используются из protobuf runtime, без дублирующих generated-классов.

```sh
(cd tools/proto && dart pub get --enforce-lockfile)
tools/proto/generate.sh
tools/proto/generate.sh --check
```

Генератор проверяет protoc 36.2; режим --check сравнивает результат с сохранёнными файлами. Повторная генерация идентична. Пять контрактных тестов C++ и пять Flutter-тестов проверяют Unicode/Timestamp/Empty/ошибки полей/неизвестные enum. C++ также проверяет RPC surface и отсутствие доверенной личности в CreateMessageRequest. Полный набор теперь содержит 60 CTest и 144 Flutter-теста; Flutter analyze без замечаний. На Linux прошли 60 CTest (обычный режим, десять повторов), ASan/UBSan и TSan по 60 тестов. На этом историческом этапе проверялись storage и контракт; переключение server/client было выполнено позже.

## Совместимость SMAPI locks

Отдельный процесс apps/backend/tests/support/smapi_lock_probe.c использует установленную SMAPI, а scripts/check_smapi_locks.py создаёт собственную временную JAM-базу. Проверяются оба направления конфликта POSIX/SMAPI, read/write lock байта 0 длины 1, доступ к соседнему байту и освобождение lock. Sleep не используется как доказательство синхронизации; handshake и процессы имеют timeout. Helper отказывается продолжать при haveshare=0.

```sh
# SMAPI_PREFIX — префикс установленного Husky, например /usr/local.
# Для поставки без установленного smapi/version.h добавьте её исходный каталог.
cc -D__UNIX__ -I"$SMAPI_PREFIX/include" ${SMAPI_VERSION_INCLUDE_DIR:+-I"$SMAPI_VERSION_INCLUDE_DIR"} \
  apps/backend/tests/support/smapi_lock_probe.c \
  "$SMAPI_PREFIX/lib/libsmapi.a" "$SMAPI_PREFIX/lib/libhusky.a" -lm \
  -o build/smapi_lock_probe
python3 scripts/check_smapi_locks.py build/smapi_lock_probe
```

Подтверждено на macOS: hpt/mac 1.9 2024-03-02, SMAPI 2.5.2 (runtime 2/0x252, date 2022-01-23), haveshare=1. На Linux amster2: hpt/lnx 1.9.0-cur 17-02-17, SMAPI 2.5.0 (runtime 2/0x250, date 11-09-15), haveshare=1. Пользователь подтвердил, что Linux-образ содержит используемую сборку HPT. Проверка выполнялась на искусственных базах с соответствующими библиотеками; рабочие базы и HPT-конфигурации не изменялись.

На этом этапе результат подтверждал только совместимый протокол блокировки; владелец дескрипторов, process mutex и journal/recovery были реализованы и проверены позже. HPT pack/replacement требуют окна обслуживания; сторонний writer, игнорирующий locking, несовместим. При смене сборки или режима sharing проверку нужно повторить.

### JAM ownership и обслуживание pack

`JamCatalog` открывает разрешённые файлы до начала RPC и объединяет hard-link
aliases по физическому `.jhr`, проверяя совпадение companion files. `JamAccess`
удерживает этот owner, process mutex и первый байт `.jhr` до окончания работы.
Парсер использует borrowed descriptors с `pread/pwrite`: представления не
открывают, не дублируют и не закрывают файлы. Read lock — `F_RDLCK`, write —
`F_WRLCK`; ожидание ограничено deadline и stop token, интервал backoff ≤10 ms.
Instance lock использует отдельный `flock`-файл, который нельзя удалять при
работающем backend: unlink создал бы второй независимый lock inode.

Каждый запрос перечитывает base header/index под lock и повторно проверяет
путь относительно открытого корня. Замена любого JAM companion file даёт
`ChangedBase`; backend не переключается на другой inode во время запроса.
Generation включает физический header identity, DateCreated и BaseMsgNum;
обычный append не меняет generation. HPT pack/replacement выполняется только
в окне обслуживания: остановить backend/HPT, сделать согласованную копию,
упаковать, затем заново открыть каталог. Переписывание существующего inode с
сохранением идентичности/DateCreated/BaseMsgNum не поддерживается как online
операция. Полный migration/recovery workflow проверен на следующих этапах (см. ниже).

Подтверждено: 98 тестов ASan/UBSan Linux после parser/SQLite fixes; bounded
libFuzzer Clang 19 — 10 000 итераций, без crash/UB. Новый ownership/locking
слой дополнительно проверяется после этих изменений; прежние результаты
не считаются проверкой ещё не включённых изменений.

### Durable append и quarantine

Перед изменением JAM SQLite сохраняет operation intent с user/operation ID,
payload digest, FTN MsgID, generation, исходными размерами и точными байтами
append/base header. SQLite WAL работает с `synchronous=FULL`. Writer публикует
текст → fsync `.jdt`, заголовок/subfields → fsync `.jhr`, index → fsync `.jdx`,
base header → fsync `.jhr`, затем подтверждает operation journal. После durable
intent commit не прерывается отключением клиента. Любая ошибка исключает
успешный ответ и блокирует новые представления базы до recovery.

Recovery под эксклюзивным lock сравнивает identity/generation, base header и
каждый surviving suffix с точным intent. Полностью записанный append повторно
синхронизируется и подтверждается. Неполный append откатывается только если
весь хвост доказуемо принадлежит операции. Чужие байты, большие размеры,
изменённый base header или generation дают persistent quarantine без truncate.

При quarantine остановите backend/HPT, сохраните согласованные копии всех
четырёх JAM-файлов и SQLite вместе с WAL/SHM до их закрытия. Сопоставьте
незавершённую запись `operations` с сохранёнными файлами; установите происхождение
каждого хвоста и проверьте сообщения через SMAPI/HPT на копии. Рабочая база
остаётся закрытой для записи. Автоматического снятия quarantine или удаления
неизвестного хвоста нет: согласованную восстановленную копию вводят в отдельном
окне обслуживания с проверкой generation и всех подтверждённых сообщений.
Не удаляйте operation journal и не заменяйте отдельный JAM companion file
слепым восстановлением — это может потерять поздние сообщения HPT.

Подтверждены artificial-fixture проверки: short writes, ENOSPC, fsync failure
на каждом этапе; `_exit` процесса после каждого из восьми write/fsync boundaries;
повторное открытие SQLite/catalog; quarantine после полного чужого append,
неизвестного хвоста и смены generation. Это не тест физического отключения питания.

### Выявленное ограничение SMAPI cached close

`scripts/check_smapi_cached_header.py` вместе с режимом `cached-close` SMAPI
helper воспроизводит устаревший base-header write на изолированной базе.
Последовательность: SMAPI открывает базу с одним сообщением и меняет highwater;
другой процесс публикует второе сообщение; SMAPI закрывает прежнее открытие.
Результат на **обеих установленных сборках**, macOS 2.5.2 и Linux 2.5.0:
`ActiveMsgs before=2, after=1, physical slots=2`, причём closing process
завершается даже при чужом exclusive first-byte lock. В исходной SMAPI
`JamCloseArea` вызывает `Jam_WriteHdrInfo` с кешированным `HdrInfo` без
дополнительного lock/refresh. Совместимость byte locks сама по себе не
подтверждает безопасность полной конкурентной работы с HPT.

Пользователь выбрал обязательный общий wrapper. Реализованы отдельные shared
leases FFIDO и exclusive flock через exec HPT; byte locks остаются вторым
уровнем. Concurrent HPT round-trip прошёл отдельную приёмку на Linux и macOS. Рабочие
FTN-файлы при воспроизведении не использовались.

Защищённый повтор `check_smapi_cached_header.py --protected` прошёл на обеих
установленных SMAPI: wrapper не допускает backend shared lease между SMAPI
open и cached close; после завершения HPT выполняется append, итоговый
`ActiveMsgs=2`, два физических слота. Это подтверждает исправление выявленного
cached-close сценария; полный HPT scan/export round-trip также прошёл на обеих ОС (см. ниже).

### Сквозная приёмка native / Web / HPT

Прошёл `scripts/check_acceptance.py` с production TLS backend, настоящим
Dart gRPC-клиентом, Chrome и Envoy 1.39.3. Два пользователя вызывают все 13 RPC:
профиль, conference/message lists, чтение с изолированной прочитанностью,
закладки/история и их timestamps, thread/reply, повтор с прежним operation_id.
Русские строки сохраняются, Empty и binary error trailers обрабатываются,
чужой HTTPS Origin отклоняется. На общей искусственной JAM-базе остаются
ровно четыре сообщения; установленный HPT экспортирует все четыре с Unicode,
FTN MsgID и двумя REPLY. Токены и TLS material существуют только во временном
каталоге; доверие ОС не меняется. Chrome использует pin только временного
сертификата fixture; native клиент проверяет отдельную временную CA.

Воспроизводимая команда после сборки backend и JS harness:

```sh
(cd apps/frontend && dart compile js tool/web_acceptance.dart -o ../../build/web-acceptance.js)
python3 scripts/check_acceptance.py \
  --envoy /absolute/path/envoy \
  --chrome '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' \
  --hpt /absolute/path/hpt
```

Отчёт последнего успешного полного сценария:
`build/native-browser-hpt-acceptance.log`. ProcessTest HPT round-trip отдельно
проверяет BaseMsgNum=42, UTF-8/cp866, 22 сообщения, десять HPT scan рядом с
backend reads/writes и повторными RPC. Прошёл на macOS HPT/SMAPI 2.5.2 и на
amster2 HPT/SMAPI 2.5.0; `build/linux-reports/hpt-roundtrip.log`. Требуется
`FFIDO_TEST_HPT=/absolute/path/hpt`, иначе optional test явно SKIP.
`scan -w` нужен из-за обнаруженного SMAPI high-water поведения при BaseMsgNum != 1;
Sent attribute не допускает повторного экспорта отправленных сообщений.

### Матрица платформ клиента

| Платформа | Release build | RPC smoke |
|---|---|---|
| Web | прошёл | Chrome → Envoy → TLS backend, все 13 RPC |
| macOS | прошёл | native Dart TLS harness, все 13 RPC; установленный app отдельно не запускался |
| Android | APK release прошёл | устройство/эмулятор не предоставлены, запуск APK не проверен |
| iOS | недоступен: установленному Xcode не хватает SDK iOS 26.5 | не проверен |
| Linux desktop | toolchain Flutter desktop в проверочной среде отсутствует | не проверен |
| Windows | Windows host/toolchain отсутствует | не проверен |

Android release содержит INTERNET, macOS Release sandbox — network client.
Native/web каналы выбираются условным импортом. Отказ недоверенному TLS
сертификату проверен настоящим gRPC client/server тестом; permissive callback
в production коде отсутствует. Успешная компиляция не считается проверкой
запущенного приложения на устройстве.

### Соответствие сценариям delta-specs

Таблица связывает каждый сценарий с проверкой. Названия test suites относятся
к CTest, клиентские файлы — к `apps/frontend/test/`. Недоступные платформы
перечислены отдельно выше; они не считаются прошедшими smoke.

| Delta spec и сценарии | Проверка |
|---|---|
| api-transport: Нет тела ответа; Русский текст без charset; Согласованные клиенты | `acceptance_flow.dart` через native и Web, Contract tests, ApiClient all typed RPCs |
| api-transport: Ошибка авторизации; Ошибки полей | GrpcTest, ApiClient status/field violations tests, browser acceptance trailers |
| api-transport: HTML вместо JSON ошибки | Chrome HTML upstream negative case в `check_acceptance.py` |
| api-transport: Неизвестный серверный статус; Некорректное успешное тело; Отмена и deadline | ApiClient tests: raw status 99, malformed protobuf, cancellation/session/deadline с именем RPC |
| api-transport: Старый маршрут | production backend содержит только gRPC service; HTTP routers/legacy bindings удалены, контракт содержит 13 RPC |
| api-transport: Превышение лимита; Некорректная пагинация | GrpcTest.TlsTrustAndResourceLimitsAreEnforced, ServicesTest.DeletedSlotsAndExtremePageBoundsKeepRealCounters |
| conference-browsing: Другой размер страницы; Повреждённый кеш; Сеть недоступна при обновлении | `repositories/conference_repository_test.dart`: schema/TTL/page-limit/fallback |
| conference-browsing: Смена пользователя или сервера; Требуется авторизация; Запрос отменён | repository и MainScreen tests: epoch, late response, cancellation, no auth fallback |
| jam-storage: Имя и файл различаются; Выход за разрешённый каталог | JamCatalog mapping/traversal/symlink/replacement tests |
| jam-storage: HPT держит блокировку; Конкурирующие отправки; Несколько операций backend | JamLock/JamAccess/Coordination suites, concurrent ServicesTest и ProcessTest.HptRoundTripAndConcurrentExportWithSharedWrapper |
| jam-storage: Удалённая запись в середине | JamWriteIntegrationTest.DeletedPhysicalSlotsKeepNumbersWithNonunitBase, SmapiDeletedMarkersAndHeaderFlagsDoNotReuseSlots |
| jam-storage: Огромная длина; Усечённый индекс | JamWriteIntegrationTest bounded/truncated/oversized cases, 10 000 bounded fuzz iterations |
| jam-storage: Сбой каждого этапа | JamRecoveryTest ENOSPC/short-write/fsync/process-exit matrix, recovery retry/quarantine tests |
| jam-storage: Русский текст HPT; Отправка через backend | actual HPT round-trip UTF-8/cp866/MsgID/REPLY на Linux/macOS и native/browser HPT export |
| jam-storage: SMAPI закрывает кешированную базу | `check_smapi_cached_header.py --protected` на обеих установленных SMAPI |
| jam-storage: Timeout wrapper или backend | HptWrapper, Coordination, JamLock и ProcessTest external lock wait |
| message-access: Поиск и последняя страница; Детали конференции | ServicesTest.EmptyFilterAndPaginationTotals, SearchCountsDatesAndConferenceSortsAreConsistent |
| message-access: Одинаковые номера в разных базах; Повторное чтение | SQLiteStoreTest.ReadKeySeparatesUserConferenceAndGeneration, ServicesTest.ReadHistoryCountersAndBookmarksArePersonal |
| message-access: Несуществующий родитель | ServicesTest.ReplyUsesParentSenderAndRejectsMissingParent |
| message-access: Ответ потерян | ServicesTest.IdempotencyHandlesConcurrentRepeatLostResponseAndDifferentUser, IdempotencySurvivesActualMetadataReopen; native/browser same-operation retry |
| message-access: Циклическая цепочка | ServicesTest.ThreadBranchPaginationMissingParentCyclesAndDeletedNodes |
| message-access: Ошибка отправки | Compose/widget/repository tests сохраняют draft/operation ID; backend fault/recovery не сообщает успех |
| user-identity: Действующий токен; Недействительный доступ; Попытка подмены | AuthServiceTest, GrpcTest auth-before-mutation и assigned sender tests |
| user-identity: Два пользователя | native/browser acceptance, ServicesTest personal data isolation |
| user-identity: Выход | ApiClient session/cancel tests, settings/profile/personal screens/widget tests |
| user-identity: Старые номера без generation; Повтор и сбой миграции | SQLiteMigration.BacksUpEveryLegacyReadWithoutReassigningNumbers, BackupCollisionRollsBackWholeMigration |
| platform-runtime: Производственная сеть; Остальные нативные платформы; Web release | platform matrix выше: сетевые permissions и три release builds; RPC только в перечисленных проверенных средах |
| platform-runtime: Недоверенный сертификат | GrpcTest.TlsTrustAndResourceLimitsAreEnforced |

Browser acceptance дополнительно проверяет HTML gateway response как
контролируемую ошибку `GetProfile`, без HTML в публичной диагностике.

### Окно миграции и резервная копия

1. Остановите backend и все HPT jobs, убедитесь, что никто не обращается к базам.
   Нельзя получать согласованную копию независимым копированием companions
   во время записи. Не удаляйте lock-файлы для обхода работающего процесса.
2. Сохраните конфигурацию, SQLite и все `.jhr/.jdt/.jdx/.jlr` каждой базы
   в отдельный каталог. Если SQLite ещё открыт, его WAL/SHM являются частью
   состояния; проще дождаться закрытия всех соединений. Для закрытой SQLite
   можно сделать самостоятельный snapshot стандартным backup API:

   ```sh
   python3 - /absolute/path/metadata.db /absolute/path/backup/metadata.db <<'PY'
   import pathlib, sqlite3, sys
   source, target = map(pathlib.Path, sys.argv[1:])
   if not source.is_file() or target.exists():
       raise SystemExit('Source missing or backup already exists')
   with sqlite3.connect(source.as_uri()+'?mode=ro', uri=True) as incoming:
       with sqlite3.connect(target) as outgoing:
           incoming.backup(outgoing)
           if outgoing.execute('PRAGMA integrity_check').fetchone()[0] != 'ok':
               raise SystemExit('Backup integrity check failed')
   PY
   ```

3. Сначала работайте с копией, отдельным config и lock, отдельными TLS ports.
   `ffido-admin provision` открывает metadata store и выполняет ту же migration,
   что backend. Проверьте `PRAGMA user_version=4`, наличие всех старых строк в
   `read_status_legacy_backup`, пустую новую `read_status`, сохранённые
   bookmarks/history. Выдавайте рабочие токены только после проверки копии.
4. Проверьте wrapper и реальную установленную SMAPI, запустите backend,
   native/Web клиент и HPT export на копии. Production HPT schedules должны
   вызывать wrapper с тем же coordination path. Самостоятельный HPT в обход
   wrapper делает гарантию целостности недействительной.
5. После проверки примените конфигурацию в окне обслуживания и одновременно
   переключите клиенты на gRPC. При pack/replacement остановите backend,
   сохраните новый согласованный backup и перезапустите каталог: generation
   изменится, старые персональные ссылки не будут приложены к другим номерам.
6. Для отката остановите процессы и восстановите согласованные данные из копии
   в отдельную staging-папку. Если после backup были новые подтверждённые
   сообщения, слепое восстановление старых JAM потеряет их; сначала сопоставьте
   MsgID и сохраните новые записи. Quarantine требует ручного расследования,
   автоматического снятия через config/admin нет.

Миграция на искусственной legacy SQLite проверена тестами сохранения всех
backup-строк, bookmarks/history, нового read state, повторного запуска и
rollback при конфликте backup. Durable recovery проверен отдельными
process/fault tests; тестирование не изменяет реальные FTN-файлы.

### Текущее покрытие после gRPC/JAM миграции

Отчёт включает core, production server и `ffido-admin`; CTest запускается
с `FFIDO_TEST_HPT`, поэтому optional HPT round-trip не пропускается. Generated,
third_party и test code исключены; production ошибки остаются в знаменателе.

| Область | Строки | Ветви | Gate |
|---|---|---|---|
| Backend | 3795/4055 = 93,59% | 1853/2173 = 85,27% | 90% / 85% — прошёл |
| JAM/auth/idempotency/recovery | 2124/2210 = 96,11% | 1111/1234 = 90,03% | 95% / 90% — прошёл |
| Flutter | 1151/1266 = 90,92% | не измеряются | 90% — прошёл |

Для повторения: `FFIDO_TEST_HPT=/absolute/path/hpt ./build.sh coverage`.
HTML/JSON backend reports находятся в `build/backend-coverage/coverage/`,
Flutter LCOV/summary — `apps/frontend/coverage/`. Gate проверяет реальные
covered/count, возвращает ненулевой exit code при нарушении. Baseline выше
сохранён для сравнения; старые количества тестов относятся к этапам внедрения.
Текущий набор: 188 CTest и 123 Flutter tests.

SQLite allocation fault tests используют документированный allocator API,
по одному отказу в prepare/bind/step/transaction и 350 позициям startup.
Lookaside отключается только внутри fault test и возвращается к зафиксированному
дефолту bundled SQLite; production настройки не меняются. I/O adapters дают
контролируемые короткие чтения/записи, EINTR, ENOSPC, fstat/read/truncate/fsync
failures. Проверки требуют отсутствия ложного успеха и сохранения подтверждённых
данных; после снятия отказа проверяется recovery и integrity_check.
OpenSSL provider failures проверяются отдельным exec, без изменения provider
state родительского тестового процесса.

Список `unmeasured.txt` перечисляет 16 заголовков без coverage mapping:
большинство содержат declarations/POD; `SquishMessageBase.h` не включён в
активную JAM-only сборку. Во Flutter отсутствуют executable lines в
`api_constants.dart`; web-only channel дополнительно проверен browser acceptance,
его исполнение не добавляется искусственно в Flutter LCOV. Непокрытые guards
для недоступных/невозможных состояний остаются в отчёте: например, неверная
длина результата SHA256, gmtime failure для uint32 timestamp на 64-bit OS,
ошибка системной настройки сигналов. Blanket exclusions и suppressions нет.

### TSan и согласованные зависимости

У protobuf generated messages поле `PROTOBUF_TSAN_DECLARE_MEMBER` зависит от
sanitizer compilation. Смешивание generated/core TSan с обычным protobuf runtime
может менять layout и приводить к падению `CheckHasBitConsistency`, поэтому
это не подтверждённый TSan-прогон. Не отключайте sanitizer macro и не подавляйте
сообщения. Все три runtime — protobuf, gRPC, Abseil — собираются теми же версиями
с TSan. OpenSSL 3 используется для сборки исходников gRPC 1.84 (его исходники
несовместимы с const API OpenSSL 4); это отдельная тестовая сборка в `build/`,
обычные проектные версии и установленные пакеты не меняются.

```sh
JOBS=4 scripts/build_sanitizer_dependencies.sh tsan
SANITIZER_DEPENDENCIES_PREFIX="$PWD/build/tsan-dependencies/prefix" ./build.sh tsan
```

Требуются существующие package dependencies c-ares/re2/zlib и OpenSSL 3.
`SANITIZER_OPENSSL_ROOT` меняет путь к OpenSSL, `SANITIZER_BUILD_DIR` — workspace сборки.
Зависимости не устанавливаются глобально. `sanitizer_cache.py` проверяет наличие
memory instrumentation выбранного sanitizer в трёх библиотеках и записывает точные CMake
package paths. Без такого prefix `build.sh tsan` останавливается с ясной ошибкой,
а не запускает заведомо несовместимую смесь библиотек.

После итогового review добавлен регрессионный сценарий неопределённой отправки:
INTERNAL/UNKNOWN/DATA_LOSS и неизвестный status могут прийти после durable intent.
Клиент сохраняет прежние operation_id/payload и блокирует редактирование до
подтверждения; subsequent quarantine rejection не снимает это состояние.
Definite validation rejection до записи по-прежнему позволяет исправить draft.
Все шесть новых widget-сценариев прошли; всего 123 Flutter tests.

Предыдущий ASan/UBSan до финального исправления instrumentation contract:
188 CTest macOS прошли с actual HPT; Linux 188 CTest прошли
(два optional/permission tests root-прогон явно SKIP). Оба пропущенных случая
отдельно прошли direct GTest от UID 1000: HPT round-trip и настоящие read-only
permissions. Отчёты: `build/current-asan-command.log`,
`build/linux-reports/current-asan-tests.log`,
`build/linux-reports/current-asan-hpt-permissions.log`.

Итоговый `./build.sh check` после исправления неопределённой отправки прошёл:
59 C++ files / 30 translation units, генерация контрактов без изменений,
Flutter analyze без замечаний и все 123 tests. Release Web и native/browser/HPT
acceptance также прошли. Логи: `build/current-final-check.log`,
`build/final-web-release.log`, `build/final-native-browser-hpt-acceptance.log`.

При финальном CMake review исправлен `ffido_contracts`: generated C++ target
теперь получает те же sanitizer/coverage flags, что core и tests. Это обязательно
для одинакового protobuf layout под TSan; инструментирование только потребителей
недостаточно. Generated исходники остаются исключёнными из итогового покрытия.

Полный повтор coverage после инструментирования C++ contract прошёл (188 CTest,
123 Flutter tests); критический порог остаётся выполнен без новых исключений.
Текущий отчёт: `build/final-contracts-coverage-repeat.log`.

TSan macOS с согласованными protobuf 36.2/gRPC 1.84.0/Abseil 20260817.0
и инструментированным generated C++ contract: все 188 CTest прошли с HPT,
без TSan suppressions (67,63 с). Отчёт:
`build/final-instrumented-tsan-command.log`.

Для ASan/UBSan применяется такая же отдельная подготовка runtime; protobuf
36.2 включает `PROTOBUF_MESSAGE_GLOBALS` под ASan, поэтому обычный release
runtime нельзя смешивать с инструментированным generated C++ contract.
Флаги instrumentation отделены от строгих warnings собственного кода;
`gtest_list_tests` имеет discovery timeout 30 с для первого старта этих библиотек.

Финальная Linux TSan matrix выявила гонку выхода startup fixtures: OpenSSL
atexit cleanup освобождал rwlock параллельно с trailing TLS cleanup EventEngine.
Одного `grpc_is_initialized()` оказалось недостаточно. `GrpcRuntime` удерживает
EventEngine до закрытия всех channels/servers, ждёт release references с deadline
и уничтожает engine на вызывающем потоке; destructor engine joins workers.
То же владение используется production main. Regression охватывает deadline,
живой reference, repeated shutdown и 25 повторов двух ранее падавших процессов.

После владения EventEngine: TSan macOS все 189 tests passed (113,27 с);
Linux — 25 повторов каждого shutdown regression и все 189 CTest прошли
(41,04 с, read-only test root SKIP проверяется отдельно UID 1000).
HPT был включён в оба полных прогона. Отчёты:
`build/final-instrumented-tsan-command.log`,
`build/linux-reports/final-tsan-race-regression.log`.

Финальный coverage с `GrpcRuntime` прошёл: 189 CTest, 123 Flutter tests,
backend 3795/4055 lines (93,59%), 1853/2173 branches (85,27%),
critical 2124/2210 lines (96,11%), 1111/1234 branches (90,03%).
Отчёт `build/final-runtime-coverage.log`; новые guard/error branches
остались в знаменателе. Непройденных coverage gates нет.

Linux GCC 14 ASan/UBSan runtime dependencies: Abseil 20260817.0 не собирается
с обоими sanitizers из-за constexpr comparison function pointer в
`hash_policy_traits.h:158`; это ошибка компиляции, не OOM. Full ASan/UBSan
matrix выполняется установленным Clang 19 с теми же pinned libraries;
обычная и TSan Linux matrix остаются GCC 14. Dependency optimization -O1
используется в отдельной диагностической сборке, core — Debug. Никакие
sanitizers/checks не отключены, installed toolchain не меняется.

Финальный macOS ASan/UBSan с согласованными instrumented runtimes и
`GrpcRuntime`: все 189 CTest прошли с HPT (24,00 с). Public dependency script
с pinned tags, install RPATH и nm memory-instrumentation validation также
успешно завершён. Отчёты: `build/final-instrumented-asan-command.log`,
`build/mac-instrumented-asan-dependencies-resumed.log`.
Обычная Linux сборка: 189 CTest прошли (30,51 с), 36 конкурентных/lock/signal
сценариев по 10 повторов прошли (78,62 с), HPT включён.
Отчёт `build/linux-reports/final-normal-command.log`.

Release builds текущего Flutter-клиента после последнего исправления retry:
Web прошёл, macOS `fido.app` 42,7 MB и Android `app-release.apk` 49,9 MB
успешно собраны. Отчёты: `build/final-web-release.log`,
`build/final-macos-release.log`, `build/final-android-release.log`.
Device/UI acceptance packaged apps не заявляется как пройденный;
iOS SDK и Windows/Linux Flutter desktop ограничения указаны в matrix выше.

## Финальная Linux ASan/UBSan-проверка с Clang 19

Инструментированные Abseil 20260817.0, protobuf 36.2 и gRPC 1.84 собраны публичным `scripts/build_sanitizer_dependencies.sh` в изолированном контейнере `amster2`. Core и сгенерированный контракт используют те же флаги. CTest завершился без ошибок: 189 зарегистрированных тестов, 38,30 с; read-only permissions пропущен при root и затем успешно выполнен вместе с HPT от UID 1000 (2 теста, 3,43 с). Отдельный запуск актуального JAM parser fuzzer с этим набором библиотек прошёл 10 000 итераций под ASan/UBSan за 5 с.

Первый запуск обнаружил ODR violation до начала тестов: gRPC 1.84 включал `descriptor.upb_minitable.c` одновременно в `libgrpc` и `libupb_descriptor_lib`. `scripts/grpc_shared_dependencies.cmake` исключает повторную компиляцию descriptor в трёх gRPC runtime-targets и добавляет зависимость на единственную библиотеку descriptor. Это изменение графа сборки, а не подавление диагностики: ASan ODR detection остаётся включённым, версии и исходники зависимостей не изменены. Повторный запуск успешно завершился. Та же конфигурация повторно проверена на macOS: ASan/UBSan — 189 тестов, 26,28 с; TSan — 189 тестов, 92,61 с.

Локальные журналы: `build/linux-reports/final-asan-clang-command.log`, `final-asan-clang-hpt-permissions.log`, `final-matched-fuzz.log`. Журналы, инструментированные библиотеки и тестовые данные исключены из Git.

После исправления дублирующего descriptor Linux TSan также повторно прошёл полный CTest: 189 зарегистрированных тестов, 76,65 с, без сообщений TSan. Пропущенная от root проверка прав вместе с HPT дополнительно прошла от UID 1000: 2 теста, 4,66 с. Журналы: `build/linux-reports/final-deduplicated-tsan-command.log` и `final-deduplicated-tsan-hpt-permissions.log`. Финальный `./build.sh check` повторно прошёл C++ formatting/clang-tidy, генерацию контрактов, Dart formatting/analyze и все 123 Flutter-теста.

## Авторизация HPT и независимые сессии (17 октября 2026)

Общий `ffido.v1.Ffido` теперь включает Login, RestoreSession и Logout.
Login принимает имя, FTN-адрес и пароль HPT без Bearer; остальные RPC используют
внутреннюю сессию. Ошибки полей типизированы, неизвестный адрес и неверный пароль
возвращают одинаковый UNAUTHENTICATED, превышение попыток — RESOURCE_EXHAUSTED.
Пароль не передаётся в metadata или URL. Ручная выдача токена удалена из CLI и UI.

Миграция SQLite v5 транзакционно нормализует адреса, сохраняет прежние user_id
и личные данные, отклоняет дубли и отзывает legacy-токены. AuthService-тесты
проверяют два устройства, независимый выход, конкурирующие первые входы,
сохранение имени, перезапуск, истечение, смену/удаление пароля, замену ключа,
отсутствие пароля/секрета сессии в SQLite и проверку прав ключа.
`GrpcTest.HptLoginTwoDevicesShareServerDataAndLogoutIsIndependent` проверяет
вход через TLS и общие письма, прочитанность, историю, закладки и независимый
Logout. `HptAuth` проверяет Include/условия HPT, пустой SessionPwd, наследование,
исключение виртуальных линков, закрытую диагностику, сбой и таймаут помощника.

Нативный и браузерный acceptance harness теперь получают сессии настоящим Login
из искусственных HPT-линков; старый `ffido-admin provision` не используется.
Секреты тестовых конфигураций находятся только во временном приватном каталоге.

Итоговые результаты этого изменения: 210/210 backend-тестов с
`FFIDO_TEST_HPT=/Users/yurik/ftn/usr/bin/hpt`, 141/141 Flutter-тестов,
`flutter analyze --no-pub` без замечаний, проверки clang-format/clang-tidy,
формата Dart, воспроизводимости generated proto и OpenSpec strict пройдены.
Web, macOS и Android release собраны. Для нативного release после integration
используется обычный `flutter build ... --release` с штатной перегенерацией
плагинов; `--no-pub` может сохранить регистрацию dev-плагина integration_test
от предыдущего отладочного запуска в установленной версии Flutter.

Повторить реальный прогон двух клиентов с уже запущенным Android-эмулятором:

```sh
python3 scripts/check_two_devices.py --android emulator-5554
```

Сценарий использует Android bridge `10.0.2.2`, действительную цепочку тестового
CA и отдельные запуски приложений без удаления их данных. После успешного
прогона обе тестовые сессии отзываются и удаляются из хранилищ. Детальные этапы
и ограничения записаны в `docs/manual-test-results.md`. Физический Android и
публичный VPS этим прогоном не проверены; iOS/Linux/Windows недоступны здесь.

## Отображение путей FTN и KOI8-R — 19 октября 2026

Change `configure-ftn-path-mappings-and-koi8-r` проверяется только на синтетических
конфигах и временных JAM. Рабочие `hpt.cfg`, `areas.cfg`, JAM и Docker Compose
ноды amster2 не менялись. Пример конфигурации, UID/GID, общий lock и команды сборки
адаптера приведены в `apps/backend/README.md`.

Проверки охватывают границы префикса, вложенные правила без каскадов, HPT basedir,
условия и относительные/вложенные include, циклы, лимиты, приватность ошибок,
соответствие areacfg активному include, каталог с `-p`, inode/dev-сверку,
JAM-корень и симлинки. Проверены provisioning и полный почтовый цикл с mapping.
Отдельный helper без адаптера проверяет явный отказ mapped-режима и прежнюю загрузку.

KOI8-R проверяется фиксированными байтовыми эталонами тела/темы/имён, приоритетом
CHRS CP866/UTF-8, fallback IBMPC/отсутствующего CHRS, отсутствием перезаписи истории,
публикациями/ответами gRPC и отказом непредставимых символов без мутации JAM.
UUE проходит загрузку, публикацию, сборку и проверку SHA-256. Установленный HPT
через SMAPI читает/экспортирует синтетические KOI8-R-письма; сырые байты сравниваются
до и после scan/pack, проверяются пакет и повторное чтение API.

Docker bind-mount-проверка выполнена на amster2 с отдельными временными файлами
и одноразовыми контейнерами `fido:120`: shared lease на хосте блокирует exclusive
в контейнере, а exclusive в контейнере блокирует wrapper на хосте до timeout.
Воспроизведение на машине с Docker и образом с `sh`/`flock`:

```sh
FFIDO_TEST_DOCKER_IMAGE=fido:120 python3 scripts/test_hpt_wrapper.py scripts/run_hpt.py
```

Без переменной Docker-проверка явно отмечается как невыполненная; обычные проверки
wrapper продолжают работать без Docker. Успешный bind mount не доказывает безопасность
фонового `exec -d` или наследование fd через Docker exec. Полный point_mail `--cycle`
требует одной среды выполнения HPT и admin, как описано в README.

Для локальной macOS-сборки потребовалось задать
`DEVELOPER_DIR=/Library/Developer/CommandLineTools`: выбранный по умолчанию Xcode
требовал принятия лицензии. Системный выбор developer directory не менялся.
Существующее предупреждение `test_process.cpp` о неиспользованном nodiscard-результате
в тесте остановки процесса не относится к изменению; проверки не отключались.

На macOS итоговая Debug-сборка прошла **350/350 CTest** с
`FFIDO_TEST_HPT=/Users/yurik/ftn/usr/bin/hpt`. Форматирование изменённых участков,
clang-tidy всех затронутых translation units и `openspec validate --strict` прошли.

Первый полный Linux-прогон от UID 1000 дал **344/350**, без пропусков.
Шесть ошибок имели общую причину: установленная в тестовом контейнере Husky
отвергала `Route nopack`. Прямой контроль показал одинаковый отказ у helper
с адаптером и без него; обычную маршрутизацию оба читали. Падали
`HptAuth.ExposesEffectiveMailTransportWithoutInventingOwnPointAka`,
`HptRoutingFixtures`, `PointMailboxProvision`, `PointMailboxCycle` и два mapped-варианта.

Для устранения причины в контейнере `ffido-check-dG62Kh` собран отдельный
статический комплект Husky в
`/tmp/ffido-path-mapping-20261019/husky-test/prefix`. Использованы исходники
из тех же ревизий, что и в успешном локальном окружении:

| Компонент | Ревизия |
| --- | --- |
| huskylib | `d3c0c1c3b643d7fce45f82d6c8378802e85d9205` |
| smapi | `c2fc9ecb0dd1ec8909e9e9709bfdd0031d5b9bf2` |
| fidoconf | `62c963a6f078905660f2c0b3a6929383823190c5` |
| areafix | `cd178f92e01d73b39bfc00b4d6359efd543dd990` |
| hpt | `c2a91d64cee0e6cd357376d30c9285ee3f9c624f` |

В сборку переданы чистые Git-снимки, без локальных изменений CMakeLists.txt.
Компоненты собираются в порядке таблицы с `BUILD_SHARED_LIBS=OFF`,
`CMAKE_INSTALL_LIBDIR=lib`, `CMAKE_INSTALL_PREFIX=<prefix>`,
`CMAKE_PREFIX_PATH=<prefix>` и `CMAKE_C_FLAGS=-I<prefix>/include`.
Параметры `husky_LIB`, `smapi_LIB`, `fidoconfig_LIB`, `areafix_LIB` явно указывают
на соответствующие `.a` в `<prefix>/lib`. CMake запускается из каталога исходников
каждого компонента: upstream получает дату сборки через `git log`.
Системные `/usr/local` и зависимости рабочего тоссера не заменялись.

При повторном конфигурировании FFIDO нужно заменить также закэшированные пути,
а не только `FFIDO_HUSKY_ROOT`. После установки согласованного комплекта:

```sh
# husky_src — каталог с исходниками компонентов из таблицы; prefix — их установка.
cmake -S . -B build/backend \
  -DFFIDO_HUSKY_ROOT="$prefix" \
  -DFFIDO_FIDOCONFIG_INCLUDE="$prefix/include" \
  -DFFIDO_FIDOCONFIG_LIBRARY="$prefix/lib/libfidoconfig.a" \
  -DFFIDO_HUSKY_LIBRARY="$prefix/lib/libhusky.a" \
  -DFFIDO_SMAPI_INCLUDE="$prefix/include" \
  -DFFIDO_SMAPI_LIBRARY="$prefix/lib/libsmapi.a" \
  -DFFIDO_SMAPI_VERSION_INCLUDE="$husky_src/smapi/smapi" \
  -DFFIDO_FIDOCONFIG_SOURCE="$husky_src/fidoconf"
cmake --build build/backend --parallel 1
FFIDO_TEST_HPT="$prefix/bin/hpt" ctest --test-dir build/backend --output-on-failure
```

Linux-контейнер ограничен 2,5 GB RAM: сборка с четырьмя GCC-процессами
завершалась OOM, поэтому используется `--parallel 1`. Тесты запускаются после
полного завершения сборки, от UID 1000; прогоны, пересёкшиеся с перелинковкой,
не используются как итоговые результаты. Исходные предупреждения upstream Husky
о `strncpy`, fallthrough и `mktemp` не скрывались и не исправлялись в рамках этой
проверки. Тесты и безопасные требования point_mail не ослаблялись.

Шесть исходных ошибок после смены тестовых зависимостей: **6/6 успешно**,
6,29 секунды. Заключительный полный Linux-прогон от UID 1000 с настоящим HPT:
**350/350 успешно, 0 ошибок, 0 пропусков**, 123,03 секунды. Итоговый macOS-прогон
предыдущего этапа: **350/350 успешно**, 66,43 секунды; после исправления Linux
код FFIDO и тесты не менялись.

Рабочая нода в `/home/yurik/fido`, её конфигурации, базы и контейнеры не менялись.
Все новые установки и сборки находятся в `/tmp/ffido-path-mapping-20261019`
тестового контейнера; на хост передавались только временные исходные архивы и
сценарии в `/tmp`. Команд к рабочему тоссеру не выполнялось.
Журналы сборок, точные команды, проверка статической линковки и полный результат
сохранены локально в `build/backend/ftn-path-mapping-reports/` (исключено из Git),
включая `ffido-linux-all-fixed.log` и `linux-husky-linkage.txt`.

## Подготовка публичного репозитория — 19 октября 2026

Change `prepare-github-publication-and-releases`: владелец выбрал MIT, новую
публичную историю без прежней `.git`, ID `io.github.hashev.ffido` и unsigned desktop.
Рабочая нода amster2 не использовалась и не менялась. Пустой `hashev/ffido` уже
настроен; исходники, commits и workflows пока не загружались.

Проверки реализации подготовки:

- 17 unittest для экспорта, исключения runtime/истории/секретов, governance,
  версий, неполных/смешанных пакетов, draft/resume, отказа подмены публичного
  релиза, release-сертификата APK, трёх ABI, вложенного MIT notice, read-only dylib
  runtime-имени перелинкованной библиотеки и обязательных legal gates — успешно.
- actionlint 1.7.11: три workflow без ошибок; shell syntax и Ruby Podfile — успешно.
- Локальные ссылки README/CONTRIBUTING/publication guide проверены; OpenSpec strict
  и whitespace-check прошли.
- C++ format/clang-tidy: 99 файлов / 51 translation unit успешно. Для штатного
  formatter исправлен только порядок двух includes в test_hpt_auth.cpp.
- Из отдельного проверочного экспорта: Flutter pub get с lock enforcement,
  analyze без замечаний, 230 тестов успешно; два существующих теста skipped.
  CMake Debug build и полный CTest с настоящим HPT: **350/350**, без пропусков,
  109,16 секунды. Использованы установленные закреплённые зависимости, новый bootstrap release-deps проверен отдельно (см. ниже).
- Android release build и macOS arm64 release build из экспорта успешны.
  MacOS baseline проекта/Pods — 15, архитектура каждого пакета соответствует
  native runner. Штатная release-перегенерация Flutter обязательна: --no-pub
  после тестов сохранял регистрацию dev-плагина integration_test.
- Созданы локальные validation APK и DMG. APK содержит три ABI и собственный
  MIT notice, но имеет debug-подпись и **не допускается к публичному выпуску**.
  DMG прошёл checksum, mount, проверку bundle ID, arm64 и ad-hoc codesign.
  Local-validation metadata имеет нулевой SHA и не обозначает публичный commit.

Локальные пакеты и журналы собираются в исключённом из Git
`build/publication-validation/`. Исторические предупреждения Flutter plugins и
upstream зависимостей не отключались. Homebrew runtime-библиотеки на этой машине
имеют minimum macOS 26: упаковщик вычисляет реальный максимум minos, а не обещает
macOS 15 по строковой метке. CI на macOS 15 должен подтвердить свой реальный baseline.

На этой машине нет Windows/Linux desktop и Intel macOS runner. Их package builds,
полная матрица GitHub Actions, реальные правила первого PR, запуск распакованных
пакетов на всех ОС и публичные anonymous downloads остаются непроверенными.
Постоянный Android release-key ещё не предоставлен. FFIDO_PUBLICATION_READY
остаётся false; workflow не выдаёт debug APK за публичный релиз.

Дополнительно bootstrap release-deps собрал из зафиксированных commit SHA
Abseil, Protobuf, gRPC, grpc-proto и весь тестовый Husky. После переключения
CMake cache на новый prefix backend пересобран и прошёл **350/350**, без пропусков,
59,59 секунды. Текущий Linux/macOS CI использует именно этот bootstrap, но
его запуск на GitHub ещё не выполнялся. Полные upstream warning logs сохраняются
в сжатом CI-артефакте, а не отключаются.

Собран и распакован validation server tar.gz macOS arm64 (Debug). Проверены
отсутствие ссылок на Homebrew/рабочие пути в runtime dependencies, загрузка
сервера до ожидаемого отказа на отсутствующем конфиге, исходные архивы и лицензии,
вложенные объектные файлы, успешная перелинковка трёх бинарников и загрузка
перелинкованного сервера. Первый холодный старт ждал проверки ad-hoc подписей
в dyld около 13 секунд; повторный быстрый запуск корректен. Это не был deadlock
в gRPC. Для smoke используется 30-секундный бюджет старта.

Серверный validation-пакет требует macOS 26.0 из-за локальных библиотек;
клиентский DMG сообщает macOS 15.0. Это локальные результаты, не доказательство
работы server Release на macOS 15. Пересборка/проверка всей release-матрицы
остаётся обязательной до объявления публичного набора готовым.

Release environment разрешает master/v* без ручного approval; через GitHub API
проверены active tag rulesets (stable creation владельцем, update/delete v*
запрещены). Master пока нельзя назначить default в пустом репозитории. Секреты
Android не добавлялись, публикация выключена.


## Первый публичный PR: проверки GitHub CI (20 октября 2026)

Новая публичная история начинается коммитом `137312c`; старая история и рабочее
дерево сохранены отдельно. [PR №1](https://github.com/hashev/ffido/pull/1) открыт
из `codex/prepare-publication` в защищённую `master`. Аудит настроек GitHub,
анонимное скачивание исходников и manifest всех 526 исходных файлов прошли.
Публичный выпуск выключен (`FFIDO_PUBLICATION_READY=false`); Releases не созданы.

Проверенные результаты GitHub runners:

| Компонент | Платформа | Проверки |
| --- | --- | --- |
| Клиент | macOS arm64 и x86_64 | analyze, 230 тестов (2 существующих пропуска), format, release build, DMG, копирование и запуск `.app` |
| Клиент | Windows x86_64 | те же проверки, ZIP, запуск распакованного exe |
| Клиент | Linux x86_64 | те же проверки, tar.gz, запуск под Xvfb |
| Клиент | Android universal | те же проверки, три ABI, встроенная лицензия, установка и запуск APK в эмуляторе Android 35 x86_64 |
| Сервер | Linux x86_64, macOS arm64 и x86_64 | build, 350/350 CTest с настоящим HPT без пропусков, format/clang-tidy, generated proto, tar.gz и полный smoke |
| Инструменты выпуска | Linux | 18 тестов экспорта, метаданных, настроек GitHub, публикации, лицензий и повторной линковки |

Клиенты, инструменты, серверы Linux/ARM macOS проверены в
[прогоне 39342682660](https://github.com/hashev/ffido/actions/runs/39342682660).
Сервер Intel macOS также успешно проверен в
[предыдущем задании](https://github.com/hashev/ffido/actions/runs/39340935463/job/118362024364).
Итоговый статус **актуального коммита PR** всегда проверяется через обязательный
`ci-required` в [проверках PR](https://github.com/hashev/ffido/pull/1/checks).

Smoke проверяет SHA-256, распаковывает пакет в новый временный каталог, фиксирует
`ldd`/`otool`, выполняет три команды `relink.sh`, запускает повторно слинкованный
admin и проверяет поставляемые admin/helper/wrapper. Сервер запускается из пакета
на синтетических базах: strict CA verify, HTTP/2 ALPN, отказ без сессии,
Dart gRPC login/read/post, bookmarks и read state. Реальные FTN-базы и amster2
для этих проверок не использовались. Все журналы содержат только тестовые данные;
закрытые ключи и рабочие конфиги в пакеты не включаются.

Выявленные CI различия устранены без отключения проверок: для C++23 backend
закреплён Xcode 26.3; объявления совместимы с clang-format 19/23; нумерация UUE
явно инициализирована перед захватом лямбдой (31 локальный UUE-тест также прошёл).
Переносимая линковка выбирает действующий macOS SDK и удаляет build-only
`--dependency-file` в формах `-Wl` и `-Xlinker`. Идентичность Linux библиотек
сравнивается по исходным байтам до `patchelf`; настоящая коллизия имён остаётся
ошибкой. Windows пути корректно обрабатываются через `url2pathname` и UTF-8.

TLS fixture использует отдельный OpenSSL config с явными CA/server extensions,
SKI/AKI и SHA-256. Локальный smoke дополнительно прошёл с LibreSSL 3.3.6 и
OpenSSL 3.5.9; macOS CI использует Homebrew OpenSSL CLI. Проверка сертификатов
и авторизации сохранена. Регрессии проверяют обработку linker-аргументов,
выбор SDK и изменяемые копии библиотек.

Пакеты пока являются временными артефактами CI. Desktop не подписан издателем
(macOS ad-hoc); APK имеет только тестовую подпись. Постоянный Android release-key
нужен перед включением публичного выпуска. Apple/Windows сертификаты и
публичная загрузка Releases в этой задаче не проверялись.

## Управляемые обновления: проверки 21 октября 2026

Изменение `add-managed-updates` находится в реализации. Проверки выполнялись
с Flutter 3.47.7 / Dart 3.13.5 и Python 3.15 в `build/update-venv`;
cryptography закреплена на 50.0.2. Production private key не создавался,
`scripts/update/public_keys.json` пока пуст: публичный выпуск намеренно
останавливается до настройки доверенного ключа по docs/github-publication.md.

Локальные результаты:

- 34 release-теста и 40 updater-тестов прошли. Проверены подписи, replay,
  выбор версии/платформы, traversal и лимиты архивов, переключение комплекта,
  блокировки, отказ миграции, журналы и совместимый rollback.
- `flutter pub get`, `flutter analyze --no-pub` прошли; 247 Flutter-тестов
  прошли, два существующих теста пропущены. Проверка форматирования 96 Dart
  файлов прошла. Использовался SDK `/Users/yurik/development/flutter-3.47.7`.
- Корневая CMake-сборка прошла. Обязательный wrapper check_ctest.py с
  FFIDO_TEST_HPT выполнил все 351 тест без пропусков. clang-format/clang-tidy:
  99 файлов / 51 translation unit. Native TLS gRPC acceptance прошёл,
  включая отказ readiness при неверном имени сертификата.
- Android release A→B (versionCode 41001→41002) реально выполнен через
  FFIDO native bridge / PackageInstaller на изолированных arm64 эмуляторах
  API 24, API 25 и API 36. Сохранены отдельный sentinel preferences и синтетическая
  сессия SecureSessionStore. Проверены STATUS_PENDING_USER_ACTION, отмена,
  чужой сертификат, другой package ID, равный и меньший versionCode; на API 36
  также отказ и выдача разрешения неизвестного источника. APK собраны с R8
  в release mode и переподписаны одним эфемерным RSA QA-ключом; это не выпуск
  с production release-key. Ключи удаляются в finally. Результаты:
  build/managed-updates-android-release-qa5/result.json и
  build/managed-updates-android-release-api24/result.json и
  build/managed-updates-android-release-api25/result.json.
  На API 36 Play Protect предложил сканирование незнакомого тестового ключа;
  выбран штатный Install without scanning, APK во внешний сервис не отправлялся.
  Play Protect глобально не отключался; API 24 использовал штатную глобальную
  настройку разрешения неизвестных источников в тестовом эмуляторе.
- Release-проверка выявила и устранила две ошибки: R8 менял имена Kotlin
  JNI descriptor/runtime classes для shared_preferences 2.5 / jni 1.1,
  а Directory.systemTemp Dart не совпадал с разрешённым Android cacheDir.
  Теперь действуют точечные keep rules без отключения shrinker; путь private
  staging сообщает native bridge. Проверка принадлежности APK кешу сохранена.
- Собран локальный linux/amd64 Docker image `ffido:managed-updates`.
  Container smoke проверил TLS, внешнее состояние и сохранность сессии,
  SQLite, сообщения, metadata/uploads после пересоздания. Дополнительный
  A→B smoke прошёл с образом B, отличающимся version/build metadata при том
  же бинарнике; это не проверка обновления между различными версиями кода.
  Дополнительно из текущих серверных исходников собран
  ffido:managed-updates-final (v1.0.1/build 41002), Docker build выполнил все
  351 CTest без пропусков. Container smoke старый A→свежий B прошёл,
  включая сохранность сессии/SQLite/сообщения/metadata/uploads и readiness
  с отказом при неверном TLS имени; это два отдельно собранных бинарника.
  Лог: build/managed-updates-container-final-upgrade.log.

macOS использует Sparkle 2.10.0 и сохраняет sandbox. Ранний Cocoa probe A→B
с ad-hoc подписями подтвердил замену bundle и ограничение legacy Keychain:
запись читалась A, а B при запрете системного UI получил errSecAuthFailed
(-25293). Пользователь согласовал системный запрос Keychain или повторный
вход после обновления. Настройки остаются на месте, токены не переносятся
в незащищённое хранилище. Рабочие записи и пароли не использовались;
отдельная тестовая запись удалена.

Сквозной Flutter macOS QA запускается отдельно:

```sh
build/update-venv/bin/python scripts/update/test_macos_flow.py \
  --flutter /path/to/flutter \
  --directory build/mac-update-qa-arm64 --architecture arm64
```

Сценарий создаёт два реальных Flutter sandbox bundle A/B с отдельными bundle ID
и эфемерным ключом, подписывает DMG и appcast, запускает default/p2 и проверяет
блокировку установки занятым профилем, повтор, восстановление обоих профилей и
preferences. Loopback HTTP разрешён только при compile-time
FFIDO_UPDATER_TESTING в QA-сборке; обычная сборка принимает только HTTPS GitHub.
Для x86_64 используется отдельный каталог и `--architecture x86_64`.
После QA нужно восстановить обычную сборку `flutter build macos --release`.
Не считать саму сборку доказательством успешной установки: результат успешного
QA записывается в result.json, отсутствие этого файла означает незавершённый тест.

Настоящий Flutter A→B с подписанным DMG успешно выполнен на arm64 и
x86_64 (Rosetta на arm64-хосте), без снятия sandbox. В обоих случаях сначала
проверен отказ при занятом p2, затем одна установка, перезапуск default/p2 и
сохранность отдельных preferences. Доказательства:
`build/managed-updates-macos-qa8/result.json` и
`build/managed-updates-macos-qa-x64/result.json`.
Sparkle наблюдает один процесс, поэтому peers согласованно закрываются перед
созданием его updater и открываются снова при ошибке. Для восстановления
профилей применяется очередь в private container: sandbox игнорирует
[NSWorkspace OpenConfiguration.arguments](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration/arguments).
Обычная production-сборка из lib/main.dart восстановлена после QA, без QA
bundle ID, ключа и loopback-разрешения. Реальный package.py сформировал arm64
DMG; smoke.py проверил его checksum, identity, build number, embedded Sparkle,
sandbox/XPC entitlements, обязательную проверку подписанного feed/архива,
затем запустил извлечённое приложение с изолированным профилем. Проверка прошла
(`build/managed-updates-macos-package-smoke.log`). Публичный ключ в этой локальной
сборке пуст, поэтому она не может установить неподписанное обновление.

Системное подтверждение legacy Keychain после настоящего Flutter A→B остаётся
ручной проверкой; ранний probe подтвердил ожидаемое ограничение ad-hoc.

Остаются обязательными реальные Windows/Linux A→B полного desktop bundle,
публичный Android release-key и полный запуск CI, проверка macOS на физическом Intel-хосте и запуск итоговой платформенной CI-матрицы. Они не
отмечаются завершёнными по результатам unit-тестов или одной сборки.


Установленный native CLI дополнительно проверен через настоящий fidoback
(не прямым вызовом Python-функции): macOS arm64 и Linux x86_64. На отдельном
managed layout с тестовыми доверенными ключами выполнены --version,
отказ apply при удерживаемом running lock, apply 1.0.0→1.0.1 и rollback.
Хеши синтетических SQLite/JAM не изменились. Для macOS использован корневой
CMake install; для Linux — копия полного runtime из свежего образа, без
container marker только в тестовых копиях native layout. Service managers
в этой проверке не запускались; stop/start/readiness отдельно проверены
native/container acceptance. Результаты:
`build/managed-updates-native-qa/mac-flow2/result.json`,
`build/managed-updates-native-linux-result.json`.

Проверка отказа SecureSessionStore дополнена тестом реального initializeApp:
PlatformException не блокирует экран входа и не удаляет адрес/имя/endpoint.
macOS получает инструкцию Keychain/повторного входа, Android — сообщение о
защищённом хранилище без упоминания Keychain. Оба случая прошли.


macOS negative QA прошёл на настоящих Flutter release bundle: запуск из
read-only DMG вернул Sparkle 1003 с инструкцией переноса в Applications,
A и preferences сохранились. Подписанный правильным feed-ключом appcast
с неверной подписью DMG отклонён Sparkle (4005, improperly signed), A не
заменён. NSError recovery suggestion теперь передаётся в Flutter вместе
с domain/code, поэтому пользователь видит способ продолжения.
Доказательства: build/managed-updates-macos-readonly2/result.json и
build/managed-updates-macos-bad-signature2/result.json.


Linux x86_64: полный Flutter bundle собран на Ubuntu 24.04 в отдельном Docker
контейнере под эмуляцией amd64. Frozen updater с закреплёнными dependencies
собран PyInstaller и реально выполнил A→B, проверил подпись и весь tar.gz,
запустил новый Flutter, получил подтверждение первого рабочего кадра и
сохранил внешний state и файл preferences. В тесте добавлен sentinel и cache
в настоящий preferences JSON: B прочитал его, очистил только cache и сохранил
sentinel. A/B используют один Flutter binary с разными подписанными metadata
и embedded identity; Windows ZIP ещё требует реального прогона.
Результат: build/managed-updates-linux-qa/flow3/result.json, A.log/B.log/freeze.log.
Повторная сборка Linux под эмуляцией остановилась с Unexpected EINTR errno;
для frozen-flow использован ранее успешно собранный и сохранённый bundle.
Это ограничение повторной сборки, не успешная проверка всей CI-матрицы.

При проверке desktop исправлены неподдерживаемый --parent, отсутствие
startup acknowledgement и размещение lock внутри заменяемого каталога.
Теперь running/operation locks находятся рядом с установкой, operation lock
удерживается до подтверждения запуска, а running lock не мешает старту B.
--preflight проверяет права до завершения клиента. Recovery распознаёт
prepared/switched journal, возвращает прежний комплект и позволяет повторить
операцию после сбоя между rename; чужой backup/root не заменяется.
40 updater unit-тестов включают ENOSPC со staging cleanup и повтором,
read-only parent, live process/operation lock, recovery и отказ чужой identity.

CI дополнен реальными Android release QA на API 24/25/35, frozen desktop QA
на Linux/Windows и installed native CLI apply/rollback на Linux/macOS.
Новый CI-код локально проверен actionlint/bash -n, удалённый CI не запускался.
Windows QA предназначен для одноразового CI-профиля, поскольку Windows known
folders не изолируются одной подменой APPDATA. Реальный signed registry/Compose
check→apply→rollback и Windows x86_64 A→B остаются непроверенными.

Итог локального этапа 2026-10-21: пользователь подтвердил отсутствие
одноразового Windows-окружения и Linux с systemd. Поэтому задачи 5.1–5.3,
6.5, 7.4 и 8.2 остаются открытыми; успешные частичные проверки выше
не заменяют их полные критерии. Финально прошли flutter analyze, 247 Flutter
тестов (2 пропущены), 40 updater и 34 release Python-теста; обычные release
сборки macOS и Android успешно собраны. Свежая Docker-сборка выполнила
351 CTest. Коммиты, публикация и удалённый CI не выполнялись.


Продолжение локальной приёмки 2026-10-21: registry/Compose полностью прошёл
на loopback registry: docker run → Compose с теми же четырьмя bind mounts
и UID/GID → check → apply v1.0.0→v1.0.1 → rollback. После каждого перехода
реальный Flutter ApiClient восстановил сессию, сообщение, read metadata,
bookmark и загрузку. Исходный Compose и ID соседнего контейнера не изменились; фактические mounts,
UID/GID и привязки портов также совпадают после apply и rollback.
Неверная Ed25519-подпись отклонена до остановки, несовместимая schema — без
переключения с повторным стартом A. Доказательство:
`build/managed-updates-compose-qa5/result.json`, команды в `commands.log`.
Скрипт: `scripts/update/test_compose_flow.py`, повтор по docs/docker.md.
Этот прогон снимает прежнее ограничение о непроверенном registry/Compose.
GitHub transport заменён fixture, registry allowlist — адресом loopback только
в QA-копии; production код/ключи не менялись. Внешней публикации нет.
A использует старый compiled server с QA-normalized BUILD/OCI identity,
B — свежий compiled server; bind mounts в этом сценарии работают с UID/GID 0:0.

macOS launchd также проверен: собственный временный LaunchAgent запускает
полный managed server, running apply отклоняется; bootout → apply → bootstrap
→ TLS gRPC readiness и bootout → rollback → bootstrap → readiness успешны.
После остановки скопированы синтетические SQLite/JAM; sentinel и integrity_check
подтверждены в backup и текущем состоянии после A→B→A. HPT в fixture не работает,
его совместная остановка не заявляется проверенной. Результат:
`build/managed-updates-launchd-qa3/service-result.json`, daemon/service-command logs.
Скрипт: `scripts/update/test_service_flow.py --bundle <native bundle> --directory <new directory>`.
Задача 6.5 остаётся открытой из-за systemd/Linux и полного сценария с HPT;
Windows и удалённая CI-матрица также остаются открытыми.


Итоговое ревью add-managed-updates (2026-10-21): исправлены следующие ошибки.

- При повторной проверке уже обнаруженного C более старый B, который всё ещё
  новее установленного A, больше не блокирует результат из-за sequence.
  Источник только с устаревшими кандидатами по-прежнему даёт ошибку.
  Исправлены Python discovery и Flutter UpdateService; проверены оба порядка
  B/C. Исторические версии пропускаются до проверки подписи, чтобы удалённый
  после ротации старый ключ не блокировал новые выпуски. Новые кандидаты
  по-прежнему требуют корректную подпись и совпадение manifest/tag/assets.
- Desktop recovery после ошибки запуска теперь использует общий recover с
  running lock. Он не заменяет каталог B поверх нового открытого окна и
  сохраняет сообщение для следующего запуска. Регрессия проверяет сохранность
  B и backup A при занятой блокировке, без повторного запуска клиента.
- Compose сохраняет подписанные manifest/signature до остановки A и до
  публикации prepared journal; ошибка записи этих файлов не останавливает A.
  Ошибка записи журнала/override после остановки запускает A снова.

Повторный сквозной loopback registry/Compose после исправлений прошёл:
`build/managed-updates-compose-review/result.json`. Production trust anchors
и allowlist не менялись. Windows/systemd и полная удалённая CI-матрица
остаются открытыми; 25/30 задач. Коммиты и внешняя публикация не выполнялись.

Проверки после ревью: flutter analyze без замечаний; 248 Flutter-тестов успешно,
2 пропущены; 45 updater и 34 release Python-теста успешно; Dart format,
Python compile, строгая валидация OpenSpec и whitespace-проверка изменённых
файлов прошли. C++/Kotlin/Swift в этом ревью не менялись; новые платформенные
сборки и CTest повторно не запускались.

Проверка release-сборок после итогового ревью (2026-10-21): Flutter 3.47.7
pub get, build macos --release и build apk --release выполнены успешно.
Android universal APK 55 587 425 байт: apksigner verify успешен (v2),
io.github.hashev.ffido, minSdk 24, armeabi-v7a/arm64-v8a/x86_64;
встроенные identity и trust anchors совпадают с исходниками.
Это локальный release-mode APK с Android Debug certificate, не публичная
сборка с постоянным release keystore.

macOS arm64: сырой Flutter .app после incremental build не прошёл строгую
проверку внешнего seal (App.framework); после пересоздания bundle seal также
не включал добавленный Sparkle.framework. Поэтому проверен именно конечный
DMG, созданный штатным scripts/release/package.py: его существующий шаг
ad-hoc codesign --force --deep --preserve-metadata=entitlements --sign -
формирует окончательный seal. Приложение из read-only mounted DMG успешно
прошло codesign --verify --deep --strict. Sandbox, application ID,
Sparkle Installer.xpc/Downloader.xpc и встроенная identity проверены.
Сырой Flutter .app без финального packaging/signing не предназначен для раздачи.
В этом прогоне x86_64 macOS не пересобирался, новую установку A→B не выполняли.

Машиночитаемый результат и SHA-256:
build/managed-updates-release-final-result.json; логи release-final-* в build/.
Production trust anchors по-прежнему пусты, локальная identity check-only:
обновления и публичный выпуск не включены. Готовность: локальная реализация
и доступная приёмка подтверждены, публичный выпуск пока не готов. Остаются
25/30 задач; Windows (5.1–5.3), systemd/Linux и полный HPT backup-сценарий
(6.5), полная удалённая CI-матрица (8.2) не закрыты. Ключи выпуска требуют
отдельного provisioning по docs/github-publication.md. Коммитов, внешней
публикации и запуска удалённого CI не было.

Реальная установка release A→B после итогового ревью (2026-10-21):

- macOS arm64 и x86_64 (Rosetta на ARM Mac): два настоящих ad-hoc release bundle
  с разными CFBundleVersion 1→2, подписанный одноразовым QA Ed25519 ключом DMG,
  установка Sparkle и перезапуск двух профилей default/p2. Занятый p2 блокирует
  обновление; после разрешения оба процесса запускаются как B. Сохранены marker,
  endpoint, имя и адрес каждого профиля. A записала и прочитала разные синтетические
  токены настоящим SecureSessionStore в legacy login Keychain; B не перезаписывала
  токены и прочитала прежние значения (SecItemCopyMatching status 0 для обоих
  профилей на обеих архитектурах). Повторный вход в успешных прогонах не потребовался.
  Проверка чтения B выполняется QA-only native probe с теми же account/service,
  что у SecureSessionStore; она не обращается к серверу и не проверяет server-side
  срок действия синтетического токена. Системные настройки Keychain не менялись,
  SecurityAgent автоматически не подтверждался. В текущем QA probe используется
  LAContext.interactionNotAllowed; production SecureSessionStore не менялся.
- Android API 36 arm64 emulator: настоящие release APK 41001→41002, один
  одноразовый QA сертификат, PackageInstaller и стандартное подтверждение ОС.
  После запуска B SharedPreferences и токен настоящего SecureSessionStore
  совпали со значениями A. Пройдены permission denial, permission grant,
  STATUS_PENDING_USER_ACTION, отмена установки, отказ чужого сертификата,
  package ID, равного и меньшего versionCode. Play Protect предложил scan
  неизвестного QA сертификата; использован штатный Install without scanning,
  APK в Google не отправлялся. Первый прогон прерван конфликтом диагностики
  UIAutomator (exit 137); повтор прошёл полностью, это не ошибка APK.

Доказательства:
- build/managed-updates-macos-ab-final-arm64/result.json
- build/managed-updates-macos-ab-final-x86/result.json
- build/managed-updates-android-ab-final-api36-retry/result.json и device.log

Сценарии используют отдельные QA entrypoints с текущими production bridge/updater,
синтетические сессии, уникальный macOS bundle ID и зарезервированный invalid
endpoint. Live-аккаунты не использовались. Удалены только созданные QA Keychain
accounts, временные Android keystore/password; эмулятор и QA-процессы закрыты.
Тестовые публичные ключи в production trust store не добавлялись.
Эти результаты снимают прежнее ограничение release-final-result.json о том,
что после последнего ревью новая установка A→B не выполнялась.
Windows/systemd и полная CI-матрица остаются открытыми; коммитов и внешней
публикации не выполнялось. Количество закрытых задач остаётся 25/30.

После QA восстановлены обычные main-target release-выходы macOS и Android
(application ID io.github.hashev.ffido, build 1). Обе сборки успешны.
Flutter analyze чистый; 248 Flutter-тестов успешно (2 пропущены),
45 updater Python-тестов успешно, Dart format/Python compile/OpenSpec strict
и whitespace-проверки прошли.

Подключение production trust anchor (2026-10-21): публичный ключ
ffido-prod-2026-01 из внешнего update-public.json добавлен в
scripts/update/public_keys.json и выбран через settings.json:update_key_id.
Штатным build_identity.py обновлены только публичные client assets и Sparkle
xcconfig; существующие локальные identity сохранены (check-only build).
Приватный seed читался только локально в память для --check-only и load_key;
его содержимое не выводилось, не копировалось в checkout и не передавалось GitHub.
Проверены совпадение пары и локальная подпись/верификация служебного challenge,
который не является release manifest. Подпись challenge не сохранялась.

Release macOS и Android собраны с подключённым публичным ключом. Реальные
встроенные public_keys.json обоих клиентов совпали с источником; macOS
Info.plist:SUPublicEDKey совпал с выбранным ключом. Android APK в этом локальном
прогоне использует обычный debug signing, production Android signing job не
запускался. Flutter analyze чистый, 248 Flutter-тестов успешно (2 пропущены),
42 release и 45 updater Python-тестов успешно, OpenSpec strict прошёл.
Тест resume Docker теперь использует изолированный trust anchor вместо
предположения, что production trust store пуст.

Read-only проверка GitHub на этом этапе:
- Repository FFIDO_PUBLICATION_READY уже равен true, значение не менялось.
- Environment release: FFIDO_UPDATE_KEY_ID отсутствует;
  secret FFIDO_UPDATE_PRIVATE_KEY отсутствует.
- Четыре Android secrets присутствуют; ANDROID_CERT_SHA256 совпадает с локальным
  сертификатом ранее использованного release keystore. Содержимое secrets API
  не возвращает, поэтому их значения удалённо не проверены.

Локальная production-конфигурация согласована, GitHub provisioning не завершён.
До подготовки полного выпуска рекомендуется FFIDO_PUBLICATION_READY=false.
Полный publish.py --check-only по inventory не запускался: Windows/полная
CI-матрица остаются открытыми. Коммитов, запусков workflow, внешней публикации
и изменений GitHub settings не выполнялось. Результат:
build/managed-updates-production-config-result.json; read-only GitHub snapshot:
build/managed-updates-production-github-check.json (только имена secrets и
публичные variables). Этот этап заменяет прежние записи о пустых trust anchors.


Реальный локальный A→B с production-ключами (2026-10-21):

- macOS arm64 и x86_64/Rosetta: appcast и DMG подписаны ключом
  ffido-prod-2026-01 из внешнего каталога ключей; Sparkle установил release
  bundle 1→2 и восстановил default/p2. Busy peer блокирует установку до
  разрешения. Настройки endpoint/name/address/marker обоих профилей сохранились.
  A записала и прочитала синтетические токены настоящим SecureSessionStore;
  B не переписывала их, SecItemCopyMatching вернул прежние значения/status 0.
  Повторный вход в этих прогонах не потребовался.
- Android API 36 и API 25: APK 41001→41002 подписаны существующим постоянным
  сертификатом 61f1f10c15f8d3724dfe19938f9923ed2878dd9c81113c90489aded29af3fbd0.
  QA entrypoint проверяет release-manifest.json/signature библиотекой
  UpdateManifest.verify со встроенным production Ed25519 anchor, размером и
  SHA-256 APK перед передачей native installer. PackageInstaller обновил A→B;
  SharedPreferences и токен реального SecureSessionStore сохранились.
  На API 25 исходные A-source/B-source собраны непосредственно через Gradle
  publicRelease/FFIDO_PUBLIC_RELEASE=true; подпись исходников проверена отдельно
  до/независимо от завершающего apksigner. На API 36 использовано финальное
  переподписание release-mode APK постоянным ключом.
- Пройдены отмена, STATUS_PENDING_USER_ACTION, отказы чужого сертификата/ID,
  равной и меньшей версии; API 36 дополнительно проверяет denial/grant источника.
  Play Protect на API 36 предложил scan: выбран штатный Install without scanning,
  APK не отправлялся Google.

На API 25 стенд слишком рано вызвал am start -W: versionCode уже изменился,
но завершающий broadcast pkg removed остановил ранний запуск. Повтор обычного
Open после завершения замены запустил B и подтвердил сохранность данных. Это
гонка стенда; launch_updated теперь повторяет неблокирующее открытие с ограничением
по времени. Два регрессионных теста проверяют повтор и timeout без ложного успеха.

Доказательства: build/managed-updates-prod-ab-result.json и отдельные result.json
в managed-updates-prod-ab-macos-arm64, managed-updates-prod-ab-macos-x86,
managed-updates-prod-ab-android25, managed-updates-prod-ab-android36. Проверка
Gradle certificates — android25/gradle-signing-result.json.

Это изолированные QA entrypoints с текущими production bridge/updater и настоящими
ключами; не публичные release candidates. macOS bundle ID уникален для стенда,
Android запускается только на выбранных одноразовых эмуляторах. Сессии синтетические
в реальных хранилищах; live-account/server-side token validity не проверяется.
Fixtures обслуживаются loopback HTTP, GitHub/CDN discovery этим прогоном не
проверяется. Приватные seed/keystore не копировались в QA output и не выводились;
пароли передаются apksigner/Gradle через environment, а ключевые файлы читаются
на месте. Синтетические Keychain accounts и временные foreign keys удалены.
FFIDO_PUBLICATION_READY проверен read-only: false. Windows/systemd и полная
CI-матрица открыты; коммитов, workflow dispatch и публикации нет.

Финальные проверки этапа production-key A→B: обычные main-target macOS/Android
release-выходы восстановлены; Android собран через Gradle publicRelease,
постоянный сертификат конечного APK подтверждён. Это локальные check-only
identity, не готовые к публикации release candidates. Flutter analyze чистый,
248 Flutter-тестов успешно (2 пропущены), 47 updater Python-тестов успешно;
Dart format, Python compile, OpenSpec strict и whitespace-проверки прошли.
В 61 текстовом QA output не найдено production seed/паролей Android; SHA-256
production keystore совпадает с исходными метаданными. Приватные значения при
проверках не выводились. Количество задач остаётся 25/30.


Итоговое ревью после подключения production-ключей (2026-10-21):

1. Исправлен silent fallback build_identity.py: опечатка в update_key_id или
   несколько anchors без выбора раньше давали пустой SUPublicEDKey. Теперь
   generator и signer используют select_update_key; проверяются все key IDs,
   canonical Base64/32 bytes и выбранный ID. Неверная конфигурация останавливает
   генератор до изменения identity, assets, xcconfig или GITHUB_ENV. Tests
   запускают настоящий generator в изолированном дереве и проверяют отсутствие
   частичных записей; отдельный valid case проверяет экранирование slash.
2. QA output directory теперь обязательно новый, с правами 0700, без пересечения
   с production key directory. Старый result.json нельзя принять за новый
   успешный прогон после ошибки. Тесты подтверждают сохранность прежнего отчёта
   и каталога ключей при отказе.
3. macOS cleanup находит все процессы точного пути изолированного bundle,
   включая перезапущенный B до записи status JSON; похожий путь fido2 и
   обычный /Applications/fido.app не затрагиваются.

Проверены текущие production key selection, локальный signer и настоящий
generator с публичной конфигурацией в изолированном дереве. Приватный seed
не выводился и не копировался. Read-only GitHub check подтвердил key ID
ffido-prod-2026-01, наличие секрета и FFIDO_PUBLICATION_READY=false; удалённые
настройки не менялись.

Проверки: 46 release и 50 updater Python-тестов успешно; Flutter analyze
без замечаний, 248 Flutter-тестов успешно (2 пропущены), Python compile и
OpenSpec strict прошли. Изменены tooling/QA и документация; native/client
установщики не менялись, release-сборки и реальные A→B в этом ревью повторно
не запускались. Предыдущие production-key A→B proofs сохраняют силу, ключи
не изменены. Windows/systemd и полная CI-матрица остаются открытыми; 25/30.
Коммитов, публикации и workflow dispatch не было.


Повторные реальные production-key A→B после последних исправлений (2026-10-22):

- macOS arm64 и x86_64 через Rosetta: release A build 1 → B build 2
  установлены Sparkle из DMG с production Ed25519-подписью. Настройки двух
  профилей сохранены; занятый профиль блокирует замену до разрешения.
  A записала и прочитала сессии через SecureSessionStore, B прочитала те же
  значения из login Keychain: preserved=true и keychain_status=0 для обоих
  профилей на обеих архитектурах. Повторный вход не потребовался.
- Android API 25 и 36: release A versionCode 41001 → B 41002 установлены
  системным PackageInstaller. Обе пары исходных Gradle APK (A-source/B-source)
  подписаны постоянным production-сертификатом. Клиент проверил манифест
  production Ed25519-ключом; настройки и защищённый токен сохранились.
  Отмена установки, чужие сертификат/applicationId, равная и меньшая версия
  отклонены; API 36 дополнительно проверяет отказ разрешения установки.
  На API 25 исправленный retry запуска B сработал без ручного открытия.
  На API 36 выбрана локальная установка без отправки APK в Play Protect.
- Каждый прогон использовал новый отдельный каталог; все четыре процесса
  завершились с кодом 0. Отчёты: build/managed-updates-prod-recheck-{macos-arm64,
  macos-x86,android25,android36}/result.json; сводный отчёт:
  build/managed-updates-prod-recheck-result.json. QA-эмуляторы остановлены.

Это реальные release-бинарники с QA entrypoint, локальным HTTP fixture и
синтетическими сессиями в настоящем защищённом хранилище. Проверена сохранность
токенов, а не их авторизация на живом сервере; загрузка с публичного GitHub/CDN
в этот локальный прогон не входит. Windows/systemd и полная CI-матрица остаются
открытыми; задачи OpenSpec 25/30. Коммитов и публикации не было.

После QA восстановлены обычные main-target release-выходы macOS и Android;
Android APK повторно проверен по production-сертификату. Identity остаётся
локальной check-only, эти выходы не предназначены для публикации.
Дополнительные проверки: 46 release + 50 updater Python-тестов прошли,
Flutter analyze без замечаний, OpenSpec strict и whitespace checks прошли.
В 62 текстовых QA output не найдено production seed/паролей; keystore SHA-256
не изменился. Контролируемых macOS QA-процессов после cleanup не осталось.


Отправка add-managed-updates в PR и первые CI findings (2026-10-22):

- В экспорт добавлен deploy/ с regression test: Compose-конфигурация входит
  в checkout для PR. Несвязанный архив prepare-github-publication исключён.
- Widget-тест уведомления теперь завершает настоящий desktop startup I/O через
  tester.runAsync до проверки UI. На Linux/Windows виртуальное время Flutter
  не дожидалось filesystem futures; проверки уведомления/черновика сохранены.
  Повторный CI подтвердил 248 passing Flutter tests и 2 существующих skip.
- Windows smoke выявил WinError 32 при удалении .ffido-ready: Flutter ещё держал
  handle записи. Теперь маркер публикуется rename временного файла после
  завершения writeAsString, поэтому updater видит только закрытый целый файл.
  Локально после исправления analyze и 17 update Flutter-тестов прошли;
  результат повторной Windows smoke должен оцениваться по последнему CI SHA.

Windows/systemd acceptance остаются открытыми. PR не означает merge или выпуск;
FFIDO_PUBLICATION_READY=false, публикация и workflow Release не запускались.


### Сверка приёмки после первого managed prerelease (2026-10-22)

Эта запись актуализирует прежние отметки об открытых Windows/CI-проверках;
исторические результаты выше сохранены.

- **5.1 и 5.3:** в CI на Windows x86_64 и Linux x86_64 успешно выполнены
  `test_desktop_flow.py` и smoke упакованного клиента. Замороженный отдельный
  updater заменяет весь ZIP/tar.gz bundle с DLL/lib/data, запускает B,
  подтверждает readiness и сохранность внешнего состояния/preferences.
  README описывает полную распаковку и первый ручной переход на updater.
  Windows-отчёт: `build/windows-timeout-fixed-diagnostics/result.json`;
  журнал подтверждён, helper завершился, B продолжает работать без DLL из
  временного runtime PyInstaller. Это один Flutter-бинарник с различными
  метаданными A/B, а не две независимо собранные версии и не проверка
  защищённой Windows/Linux-сессии.
- **5.2:** `scripts/update/test_desktop.py` покрывает неверные подпись/пакет,
  неполный bundle, отказ между rename и восстановление после прерывания,
  нехватку места, read-only каталог, параллельный updater, работающий процесс,
  ошибку запуска B и безопасный rollback. Эти тесты и desktop smoke прошли
  в CI; исходная причина Windows timeout устранена без увеличения таймаута.
- **8.2:** полная матрица прошла на master `a564b0f`:
  [CI после merge](https://github.com/hashev/ffido/actions/runs/39761453319)
  и [Release](https://github.com/hashev/ffido/actions/runs/39766799249).
  Локальные сохранённые результаты: `build/managed-updates-master-ci-result.json`
  и `build/managed-updates-first-prerelease-ci-result.json`.
  Реальные macOS arm64/x86_64 A→B с двумя профилями и Android API 25/36
  release A→B с production-ключами подтверждены отдельной записью выше и
  `build/managed-updates-prod-recheck-result.json`: настройки и токены
  сохранены в настоящих защищённых хранилищах. Сессии синтетические;
  авторизация живого аккаунта и переход между двумя публичными managed
  релизами этим локальным прогоном не проверялись.

**6.5 остаётся открытым:** настоящая systemd-проверка не выполнена.
Эта сверка изменяет документацию и чек-лист, новых сборок/установок,
коммитов и публикации не выполняет. Итог: 29/30 задач, без архивации.

## Закреплённые входы CI

`scripts/release/dependencies.lock.json` — перечень существующих native-ревизий,
CMake-зависимостей и выбранных инструментов. Изменение версии делается явно в lock,
с проверкой совместимого набора Protobuf/gRPC. Не запускайте обновление зависимостей
для устранения промаха кеша. Flutter по-прежнему устанавливает `pubspec.lock` с
`--enforce-lockfile`.

```sh
python3 scripts/release/dependency_lock.py native grpc revision
python3 scripts/release/cache_key.py --describe
python3 -m unittest discover -s scripts/release -p test_cache_key.py -v
```

Fingerprint проверяет профиль Linux Clang 19 либо Xcode 26.3 на macOS и включает
фактические compiler/SDK, target, ABI стандартной библиотеки, версии системных
библиотек и параметры. Нужны C/C++ compiler, CMake, pkg-config и системные re2,
c-ares, OpenSSL, zlib. Для macOS выбирайте требуемый Xcode через `DEVELOPER_DIR`.
Неподдерживаемое окружение завершается с указанием ожидаемого и фактического
профиля; lock не меняется. Метка образа runner и ядро ОС не являются входами.
Подробные значимые входы записываются в `build/native-profile.json`.

Тесты `test_cache_key.py` проверяют совпадение поддерживаемого профиля, отказ для
другого компилятора/Xcode и инвалидацию компонентов по транзитивным зависимостям.
На текущей локальной машине SDK 27.0 отличается от выбранного CI Xcode 26.3;
успешный fingerprint этого CI-профиля локально не подтверждён.

### Кеши сборки и анализа

Workflow `native-dependencies.yml` прогревает компоненты из master (или вручную).
Каждый компонент содержит prefix и соответствующие исходники с completion
manifest. Восстановление проверяет все файлы и checksums, затем собирает общий
prefix и заново создаёт `ffido-cache.cmake`. Cache hit не запускает CMake для
библиотек. Частичный или повреждённый компонент пересобирается; отсутствие кеша
разрешено. Для локального cold build выберите новый `FFIDO_DEPS_WORK`; для CI
удалите соответствующий `native-v2-*` cache через GitHub Actions. Не копируйте
PR-кеши в доверенный namespace. В snapshots входят только сборочные исходники и
prefix, без конфигурации пользователя, FTN-баз и production-ключей.

Backend использует закреплённый ccache 4.14.2 (500 MiB на платформу), который сам
проверяет compiler content, flags и заголовки. Широкое восстановление object cache
не означает совместимость native-prefix: для него разрешены только точные ключи.
C++-анализ кешируется целиком по платформе, исходникам/заголовкам, generated
contracts, compile database, lock, compiler/SDK/ABI, clang-tidy и правилам проверки.
Отрицательные/неполные записи не принимаются. Тесты, сборки и smoke не заменяются
кешированным статусом. После configure/build можно принудительно повторить анализ:

```sh
python3 scripts/release/analysis_cache.py run --force
```

Для команды необходим `build/native-profile.json` текущей сборки. Проверка ключей
и обхода кеша без подходящего SDK выполняется через `test_analysis_cache.py`.

### Общие Android fixtures

В CI producer готовит два QA APK A/B и негативные варианты, затем три отдельных
runner проверяют API 24/25/35. Полный набор пяти APK и `fixtures.json` передаётся
artifact с retention 2 дня; закрытые QA-ключи и password удаляются и не загружаются.
Изменённый SHA, origin, версия или checksum отклоняются. Production-ключи с этим
режимом несовместимы; прежний отдельный ручной production-сценарий сохранён.

```sh
(cd apps/frontend && flutter pub get --enforce-lockfile)
python3 scripts/update/test_android_flow.py --prepare-only --flutter "$(command -v flutter)" --sdk "$ANDROID_HOME" --directory build/android-fixtures
python3 scripts/update/test_android_flow.py --fixtures build/android-fixtures --sdk "$ANDROID_HOME" --serial emulator-5554 --directory build/android-update-qa-local
FFIDO_ANDROID_SMOKE_API=24 FFIDO_ANDROID_FIXTURES="$PWD/build/android-fixtures" bash scripts/release/android_smoke.sh
```

Второй шаг выполнения требует явно выбранного одноразового эмулятора. Полный smoke
также требует Linux/KVM, `RUNNER_TEMP` и упакованный validation APK в build/packages.
QA origin всегда `http://127.0.0.1:8765`; занятый порт считается ошибкой.
Build-tools — 36.0.0. Emulator Linux 37.2.12 и образы x86_64 API 24/default r8,
25/default r1, 35/google_apis r9 закреплены URL и опубликованной Google SHA1 в lock.
`scripts/release/android_sdk.py` проверяет архив и revision перед заменой SDK;
готовые версии кешируются раздельно. ADB повторяет только безопасные команды при
распознанной потере транспорта (не более трёх попыток, до 30 секунд на команду).
Установка APK имеет отдельный лимит 120 секунд без повторной установки; ошибки
установки, приложения и assertions остаются ошибками. UIAutomator XML передаётся
через adb pull и полностью разбирается, очистка logcat ограничена буфером main. Диагностики — artifacts
`android-qa-api*`, `android-fixture-build-logs`; исходная ошибка не маскируется
ошибкой получения logcat.

### Измерение ускорения

Исходный стабильный run: [40305500091](https://github.com/hashev/ffido/actions/runs/40305500091),
SHA `835af21fb1f5fe26c68474c369c13339de1cc880`: native Linux 46м22с, clang-tidy
macOS Intel 19м01с, Android smoke 10м24с, release APK после матрицы 4м21с.
Это baseline одного запуска. После внедрения требуются холодный запуск и три
сопоставимых тёплых PR-прогона без backend-изменений, отдельно backend-изменение.
Сравниваются SHA/матрица, queue/execution, `ci-metrics`, native restore и
runner-minutes. Цель: медиана тёплого execution critical path ≤20 минут,
native restore ≤3 минут. Итоговая серия GitHub-прогонов приведена ниже;
локальные unit-тесты и сборки не заменяют измерение CI.

Онлайн-сводка timings предварительная, пока выполняются metrics и финальные
агрегаторы. Для приёмки нужны окончательные данные Jobs API завершённого запуска:
они включают длительности metrics/gates. Время ожидания зависимостей вычитается
из ожидания runner; runner-minutes означают сумму исполнения без тарифного округления.
На macOS brew не обновляет metadata и уже установленные формулы автоматически;
фактические версии по-прежнему входят в fingerprint.

### Локальная проверка реализации, 26 октября 2026

- Flutter 3.47.7: установка с enforce-lockfile, analyze без замечаний,
  275 пройденных тестов и 2 существующих skip.
- Корневой Debug backend на macOS: 364/364 CTest с настоящим HPT.
- Из одного producer-комплекта fixtures выполнены реальные системные обновления
  A→B на отдельных одноразовых ARM64-эмуляторах API 24 и 25, с сохранением настроек
  и secure session и отклонением негативных APK. API 35 и x86_64 здесь не проверены.
- ccache 4.14.2: повтор идентичной компиляции дал hit, смена flags и compiler —
  miss; результат объекта с изменённым define отличается.
- Native Linux ARM64/Clang 19: холодная сборка всех восьми компонентов прошла;
  повторная проверка/сборка prefix заняла 4,94 с, восемь hits без CMake для библиотек.
  Это локальный BuildKit cache mount, а не время загрузки GitHub cache.
- Архивы Linux emulator 37.2.12 и API 24 x86_64 r8 скачаны и проверены;
  avdmanager создал AVD из установленного таким способом комплекта. Для emulator
  installer создаёт package.xml, который обычно создаётся sdkmanager; без этой
  регистрации generic package не распознаётся. Сам Linux-эмулятор на macOS не запускался.

Первый полный Docker/Linux ARM64 CTest дал 363/364: SIGABRT в
`ProcessTest.SignalsAtIdleAndInstanceLockIsReleased`. Двадцать изолированных
повторов этого теста прошли; причина первого сбоя не установлена. Это ограничение
проверки, а не основание отключать тест или автоматически повторять CI.

Повторный полный Linux ARM64 CTest прошёл 364/364; исходный единичный SIGABRT
остаётся отмеченным как невоспроизведённый сбой. Нативный prefix затем перенесён
в другой каталог с удалением старого пути и build directories библиотек;
CMake заново создал и собрал сервер и helper с новым prefix. Обычная Docker-упаковка
на ARM64 ожидаемо отклонена: поддерживаемый контейнерный пакет — Linux x86_64.
Его сборка/упаковка и полная CI-матрица требуют GitHub runner; обход архитектурной
проверки для локального теста не добавлялся.

Docker использует отдельный профиль, рассчитанный внутри toolchain image.
Компоненты `docker-native-v1-*` переносятся GitHub cache → import target →
BuildKit cache mount; после сборки snapshot target экспортирует их обратно,
и сохраняются только новые завершённые компоненты с совпавшими входами.
Основной image build сохраняет обычный BuildKit cache. Это необходимо потому,
что сам `type=gha` не переносит cache mounts между daemon.

Локально экспортированы 424 MB snapshots, создан новый BuildKit daemon без
локальных слоёв, восстановлены все восемь компонентов, проверены manifest и
точные ключи. Сборка native-prefix на этом daemon дала восемь hits за около
5 секунд без компиляции библиотек. Тестовый builder после проверки удалён.
Workflow прогрева включает Docker-профиль и выполняется из master; его manual
запуск также выбирает master. Эти проверки не заменяют измерение GitHub cache
transfer и целевой Linux x86_64-сборки.

Итоговые локальные проверки: 80 release-tools и 60 updater Python-тестов,
`actionlint`, Python compile и `git diff --check` пройдены. Итоговый набор изменений
проверен на случайные секреты; рабочие конфигурации и FTN-данные не включены.
Целевая Linux x86_64-упаковка, Windows/macOS Intel и GitHub cache transfer/тайминги
остаются предметом CI-приёмки.

### Промежуточное измерение GitHub CI, 26 октября 2026

Source SHA `2df4c4f1e94f35cb0a2d4cf5b95847db79fc5380`, проверенный merge SHA
`e4585851c415a5d88d2b767654ed8fcfe1a449f0`. Оба запуска используют одинаковые
входы и полную матрицу: пять client jobs, три backend jobs, Docker, один producer
APK A/B, три независимых Android API 24/25/35 и обязательные проверки/агрегаторы.
Все задания завершились успешно.

Данные взяты из окончательного Jobs API, включая metrics и финальные gates:
[холодный attempt 1](https://github.com/hashev/ffido/actions/runs/40345336652/attempts/1),
[тёплый attempt 2](https://github.com/hashev/ffido/actions/runs/40345336652/attempts/2).

| Показатель | Холодный | Тёплый №1 |
|---|---:|---:|
| Execution critical path, без очереди | 110 мин 20 с | 20 мин 41 с |
| Суммарное исполнение runner, без тарифных множителей | 364,90 мин | 94,18 мин |
| Максимальное ожидание runner отдельным job, без dependency wait | 37 с | 12 с |
| Backend Linux job | 76 мин 40 с | 4 мин 38 с |
| Backend macOS ARM job | 47 мин 33 с | 7 мин 11 с |
| Backend macOS Intel job | 110 мин 04 с | 20 мин 27 с |
| Docker job | 76 мин 49 с | 4 мин 20 с |
| Native prepare Linux | 59 мин 33 с | 27 с |
| Native prepare macOS ARM | 30 мин 30 с | 44 с |
| Native prepare macOS Intel | 71 мин 34 с | 1 мин 46 с |

Показанные GitHub 1 ч 55 мин 57 с первого запуска включают ожидание отмены
предыдущего PR-прогона до выдачи jobs. Оно отдельно от runner queue в таблице.
Критический путь сократился примерно на 81%; native prepare всех трёх платформ
уложился в 3 минуты. Каждый комплект дал восемь проверенных hits. C++-анализ
переиспользован по точному совпадению входов, CTest и smoke запускались заново;
Docker исполнил тесты с новым `FFIDO_TEST_RUN` для attempt 2.

Первый тёплый критический путь превышает целевые 20 минут на 41 секунду.
На этом промежуточном этапе медиана трёх прогонов и отдельное backend-изменение
ещё не были измерены. Итоговая приёмочная серия приведена ниже.

По журналам подготовлены дополнительные исправления:

- Ccache получал версию `pr.16.e4585851` из GitHub-переменных FFIDO и каждый раз
  отвергал собственный сохранённый бинарник как не соответствующий 4.14.2.
  Только в subprocess его сборки удаляется `GITHUB_REF`, версия выводится из
  закреплённого Git tag. Реальная локальная сборка с окружением PR дала 4.14.2;
  повтор занял 0,06 с и не изменил бинарник.
- Установка Linux GUI-пакетов через Azure mirror заняла 7 мин 50 с в холодном
  прогоне и более 10 минут в тёплом, задерживая старт Android QA. Клиент получает
  тот же официальный Ubuntu archive и ограниченные сетевые таймауты, что backend.
- Backend после brew использовал Python 3.14 вместо объявленного в lock 3.12.
  Подключены закреплённый Python и pip cache по requirements. Для cryptography
  50.0.2 PyPI не публикует macOS Intel wheels: смена Python сама по себе не устраняет
  компиляцию, кеш pip сохраняет собранный wheel для последующих запусков.

Эффект этих дополнительных правок на GitHub пока не измерен. Локально прошли
83 release-tools теста, actionlint, bash syntax и git diff --check; сценарий
ccache проверен реальной холодной и тёплой сборкой с GitHub-переменными.


Отладочный [прогон 7bb0cf3](https://github.com/hashev/ffido/actions/runs/40374891128)
не входит в успешную тёплую выборку: API 25 превысил прежний общий лимит установки
APK 30 секунд, API 24 сообщил ошибку очистки logcat. Артефакты обоих API сохранили
emulator.log и device-all.log после ошибки. Установка Linux GUI-пакетов в этом
прогоне заняла 24 секунды, подтвердив устранение задержки Azure mirror.

При локальной проверке дополнительно воспроизведён обрыв чтения UIAutomator XML
через adb shell cat на 4096 байтах с кодом 255. После замены на adb pull, ограничения
очистки logcat буфером main и отдельного конечного лимита установки APK оба
одноразовых ARM64-эмулятора API 24/25 прошли полный системный сценарий A→B.
62 updater-теста проверяют в том числе отказ при неполном XML и отсутствие повтора
установки после таймаута. Для следующих CI сохранение полного inputs.json анализа
вынесено перед запуском clang-tidy, чтобы можно было объяснять расхождения ключей.

Путь интерпретатора входит в compile database как FFIDO_PYTHON для C++-тестов.
Его смена правомерно инвалидирует полный анализ; при закреплении Python CMake
получает явный Python3_EXECUTABLE из того же окружения, что smoke и скрипты.
Дальнейшие сопоставимые замеры выполняются после стабилизации этих входов.


После завершения отладочного job подтверждено: ключ macOS Intel анализа
22e6aa3a12425735e00ce5ab9e3365369f7d397c79305967ab51eb932fc7ca37 совпал с
предыдущими прогонами, но запись отсутствовала и была создана заново. Поэтому
конкретный промах этого job не объясняется сменой Python или backend-входов.
Cache Usage API сообщил 9 902 644 919 байт и 75 записей; среди них SDK Flutter
занимали 2,22 GB (macOS ARM), 2,22 GB (macOS Intel) и 1,72 GB (Linux).
Это соответствует вытеснению записей при заполнении общего хранилища:
[политика GitHub cache eviction](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching#usage-limits-and-eviction-policy).

В build/release отключено сохранение полного Flutter SDK, сохранён отдельный
pub-cache закреплённого action. SDK устанавливается тем же action с той же
версией Flutter из lock; CI не увеличивает платный лимит хранилища. Удаляется
только неиспользуемый SDK-кеш текущего PR, чтобы освободить запас; native,
analysis, pub и кеши других refs сохраняются. Повторные успешные замеры должны
подтвердить, что полезные записи переживают всю матрицу.


Все установки CI Linux-пакетов (portable clang-format, клиент, backend,
container, публикация и прогрев) используют scripts/release/linux_packages.sh.
В подготовительном запуске 566cdd9 все Android API уже прошли, но переносимая
проверка более 30 минут ждала apt update через ещё не заменённый Azure
mirror. Общий helper устраняет это расхождение между jobs без смены пакетов.
Тесты проверяют замену только нужного mirror, сохранение прочих репозиториев,
передачу пакетов/таймаутов и прекращение установки при ошибке update. Пройдены
88 release-tools тестов и отдельный запуск трёх helper-тестов в Linux-контейнере.


Первый полный тёплый запуск 0efeb53 (40386292479/attempts/1) прошёл с критическим
путём 11 мин 54 с и native prepare 25–134 с. Во втором запуске тот же SHA дал
Windows WinError 32 при удалении .ffido-launch-probe в исходном desktop smoke.
Этот ошибочный запуск не входит в успешную выборку; первый остаётся промежуточным
измерением до исправления, окончательная серия начинается заново.

Причина — confirmDesktopStartup вызывался и main после initializeApp, и UpdateShell
в loading/reader UI. Второй читатель мог удерживать probe после появления ready.
Из UpdateShell удалён дублирующий вызов; единственный publisher остаётся после
инициализации main. Удаление файлов и readiness assertions desktop smoke не менялись.
Регрессионный widget-тест проверяет отсутствие probe I/O при создании оболочки;
контрольный post-frame callback подтверждает работу перехвата I/O. Локально прошли
276 Flutter-тестов, 2 существующих skip, enforce-lockfile и analyze без замечаний.


Запуск b7de212 (40391324741) подтвердил исправление Windows readiness, но был
исключён из приёмки из-за ошибки Android API 35: ожидание результата foreign-key
истекло при вытеснении старых Flutter-событий из main logcat. Повторный snapshot
кольцевого буфера менял длину records(), поэтому срез по предыдущему count мог
пропустить новый результат. Assertions и их таймауты не ослабляются.

QA теперь ведёт непрерывный logcat main/flutter в flutter-stream.log, открытый
после очистки буфера и до запуска A. События читаются из сохраняемого файла;
неполная последняя строка ожидает завершения, повреждённый полный JSON — ошибка.
Остановка потока — явная ошибка, завершение reader-процесса ограничено 5 секундами
с последующим kill и конечным ожиданием. Все logs сохраняются прежним artifact
правилом. Пройдены 64 updater-теста и реальные локальные A→B на API 24/25 с
сохранением настроек/session и всеми негативными APK-проверками.


### Итоговая приёмочная серия ускорения CI

Три последовательных полных PR-прогона выполнены без изменений исходников между
attempts: source SHA `5828d7c55028aca35bc0ac2e502fb58348891b1c`, merge SHA
`08c39be33a5b6bed75133ff6c65364a6c1d50a5b`. Каждый завершился success:
18 jobs, пять клиентских целей (Linux, Windows, Android, macOS ARM/Intel), три
backend-платформы (Linux x86_64, macOS ARM64/x86_64), Docker, portable/release-tools,
общая подготовка A/B и отдельные Android API 24/25/35, metrics и итоговые gates.
CTest, packaged smoke и реальные обновления запускались заново в каждом attempt.

| Прогон | Критический путь исполнения | Max очередь runner | Native prepare Linux / ARM / Intel | Docker native prepare | Runner-minutes |
|---|---:|---:|---:|---:|---:|
| [Тёплый 1](https://github.com/hashev/ffido/actions/runs/40395297896/attempts/1) | 12 мин 27 с | 3 с | 39 / 30 / 65 с | 34 с | 75.17 |
| [Тёплый 2](https://github.com/hashev/ffido/actions/runs/40395297896/attempts/2) | 15 мин 58 с | 17 с | 34 / 37 / 110 с | 38 с | 80.02 |
| [Тёплый 3](https://github.com/hashev/ffido/actions/runs/40395297896/attempts/3) | 11 мин 25 с | 63 с | 34 / 42 / 94 с | 29 с | 72.88 |

Медиана критического пути — **12 мин 27 с**, максимум — **15 мин 58 с**:
цель ≤20 минут выполнена всеми тремя запусками. Native prepare включает restore,
проверку целостности восьми компонентов и сборку итогового prefix; максимум
**110 с**, цель ≤180 с выполнена. На каждой из трёх backend-платформ во всех
attempts подтверждены восемь уникальных native hits и точное совпадение полного
набора входов C++-анализа. Хранилище кеша сохраняло 9 799 565 160 байт на каждом
замере; полезные записи пережили повторные полные матрицы.

Очередь в таблице — максимальное ожидание свободного runner отдельной задачей,
без ожидания зависимых jobs; это не слагаемое, которое нужно просто прибавить к
execution critical path. Runner-minutes — суммарное исполнение всех jobs без
тарифных коэффициентов и округлений. Метрики пересчитаны по окончательным Jobs API,
а не по предварительному отчёту ещё работающего workflow.

Холодный [40345336652/1](https://github.com/hashev/ffido/actions/runs/40345336652/attempts/1)
с source `2df4c4f1e94f35cb0a2d4cf5b95847db79fc5380`, merge
`e4585851c415a5d88d2b767654ed8fcfe1a449f0` имел execution critical path
110 мин 20 с и 364,90 runner-minutes (подробности выше). Это исторический холодный
замер до исправлений ccache, Python, mirror, давления SDK-кешей и QA; он не
выдаётся за идентичную финальной конфигурацию. Сопоставимость медианы обеспечена
тремя финальными attempts на одном source/merge SHA. Промежуточные ошибочные
запуски и ранний тёплый 20:41 исключены из этой серии, причины описаны выше.


Отдельный [backend-прогон](https://github.com/hashev/ffido/actions/runs/40401711369/attempts/1) проверил изменение общего заголовка:
source `2dab68057c39b65cb9a94209f6cf2c903feafb97`, merge `c46112a65f79e2035713432f03768d42f423eb23`.
Все 18 jobs успешны; критический путь **30 мин 37 с**, runner-minutes
**113.82**, max очередь runner **4 с**. Native prepare
Linux/ARM/Intel — **35/35/100 с**, Docker prepare — **37 с**. На каждой платформе
сохранены восемь native hits, но получен ожидаемый analysis miss и выполнен
полный C++-анализ. Сравнение artifacts `analysis-inputs-*` с тёплой серией
показало единственное изменение — SHA `apps/backend/include/domain/message.hpp`;
`database`, `native`, `tidy` и остальные файлы идентичны. Это проверка корректной
инвалидации, а не тёплый PR без backend-изменений; время не включается в медиану.
Проверочный комментарий удалён побайтным восстановлением исходного заголовка,
итоговый diff backend пуст. Cache Usage API после этого прогона —
10709392460 байт; для окончательного коммита
дополнительно проверяется повторное использование исходного ключа анализа.

## Текстовый кросспостинг, 27 октября 2026

Добавлены проверки выбора нескольких эх, формата GoldED+, частичного результата,
стабильности operation_id/MSGID и отсутствия дублей после повторов. Серверные
тесты охватывают 1/20/21 дополнительных адресатов, предварительные отказы без
записи, непредставимый текст, REPLY только в исходной эхе, отзыв прав во время
публикации, смену поколения базы, quarantine, конкурентные повторы и снимок
профиля при продолжении. SQLite-тесты проверяют неизменяемый план, изоляцию
пользователей и сохранение после повторного открытия БД. Прогресс группы
определяется по durable дочерним операциям, без отдельного дублирующего флага.

Для воспроизведения отдельного smoke-теста на временных JAM/SQLite-файлах:

```sh
python3 scripts/check_crosspost_acceptance.py \
  --build-dir build/backend --envoy /absolute/path/to/envoy
```

Нужны Dart из закреплённого Flutter, protoc и собранный сервер. Скрипт создаёт
временный CA/сертификат и тестовую конфигурацию HPT, проверяет native TLS gRPC
и бинарный gRPC-Web через штатный TLS Envoy, затем повторяет запросы после
перезапуска процесса сервера, имитируя потерю ответа. Проверяются три копии,
блок Originally/Crossposted, стабильные ссылки/MSGID и ровно два сообщения в
каждой эхе (по одному от каждого транспорта). Секреты не выводятся, рабочие
FTN-базы не используются. Оба транспортных сценария пройдены локально.

Для локальной сборки использован существующий cache preset
`build/publication-deps/prefix/ffido-cache.cmake` с gRPC 1.84 и OpenSSL 3 из
`/opt/homebrew/opt/openssl@3`; системные gRPC 1.85/OpenSSL 4 не соответствуют
этому набору. Dart-проверки выполняются установленным Flutter 3.47.7.
Проверка gRPC-Web здесь выполняется протокольным клиентом через Envoy;
ручная проверка интерфейса в браузере и на устройствах не выполнялась.

Итоговые проверки: Debug-конфигурация и сборка корневого CMake, все 378 CTest
с закреплённым HPT, штатные проверки форматирования и clang-tidy (99 файлов,
51 единица трансляции; изменённый позднее gRPC-тест проверен отдельно),
`tools/proto/generate.sh --check`, форматирование Dart и `flutter analyze --no-pub`
пройдены. Полный Flutter-набор: 296 пройденных тестов и два штатных пропуска платформенных сценариев;
результат полного набора и ограничения относятся к локальной macOS-среде.

## План ускорения CI выпуска кросспостинга 1.0.4

Наблюдение для [прогона 40486774998](https://github.com/hashev/ffido/actions/runs/40486774998):
это первая сборка ветки `codex/echo-crossposting-v1.0.4`, основанной на ещё
не слитом PR #16. Подготовка native-зависимостей Linux началась в 10:14:43 UTC
27 октября и превысила целевые 3 минуты восстановления тёплого кеша.
Cache API показал все три платформенных `native-v2-grpc-*` только в
`refs/pull/16/merge`; новая ветка не может использовать их как кеш master.
Поэтому этот прогон нельзя считать тёплым замером. Суммарный кеш репозитория
на момент проверки занимал 9 388 387 290 байт (181 запись), близко к лимиту;
отдельно нужно контролировать вытеснение полезных записей.

План следующих улучшений и проверки результата:

- [ ] После согласованного слияния #16 прогреть штатным workflow Native dependencies
  доверенные кеши master для Linux x86_64 и обеих macOS; проверить точные ключи,
  manifests, происхождение и отсутствие configure/build/install при hit.
  PR-кеши вручную в доверенную область не переносить.
- [ ] До следующего стабильного тега проверить наличие всех компонентов master
  через Cache API и один сопоставимый PR-прогон: native restore ≤3 минут,
  медиана тёплого критического пути ≤20 минут; отдельно учитывать очередь и
  холодную сборку. Сохранить конечные jobs/metrics, а не промежуточную оценку.
- [ ] Если общий backend-заголовок снова приводит к длительному полному clang-tidy,
  спроектировать повторное использование результатов по единицам трансляции с
  полным транзитивным хешем заголовков, флагов, compiler/SDK и контрактов; доказать
  тестами обязательную инвалидацию зависимых файлов. CTest и обязательные gates
  продолжать выполнять на каждом прогоне.
- [ ] Проанализировать размер и частоту использования compiler/native/analysis кешей.
  После подтверждённого прогрева master очистить только устаревшие PR-записи,
  установить бюджет хранения и предупреждение о близком вытеснении. Не кешировать
  повторно полный Flutter SDK и не удалять активные кеши до появления замены.
- [ ] При подготовке стабильного тега исключать одновременную сборку устаревшего
  dev-релиза того же дерева: отменять только явно заменённый прогон, сохраняя
  полный CI и проверки публикации итогового стабильного выпуска.

### Конечный холодный замер 27 октября

[Ручной CI 40486774998](https://github.com/hashev/ffido/actions/runs/40486774998)
для `56f08324ca992f28bd21d7a1e383bb2906a82d33` завершился неуспешно:
единственная исходная ошибка — clang-tidy macOS Intel в компараторе сортировки
эх (`clang-analyzer-cplusplus.Move`); зависимые агрегаторы также красные.
Остальные платформенные jobs, включая контейнер и Android QA, успешны.
Это не подтверждение готовности релиза: требуется новый полный зелёный прогон.

Конечные данные jobs, рассчитанные штатным `scripts/release/ci_metrics.py`:
критический путь исполнения **91,6 минуты**, суммарно **305,4 runner-minutes**.

| Backend | Native dependencies | Configure/build | C++ checks |
|---|---:|---:|---:|
| macOS ARM64 | 27 мин 20 с | 1 мин 34 с | 5 мин 56 с |
| macOS Intel | 60 мин 52 с | 4 мин 24 с | 16 мин 54 с |
| Linux x86_64 | 36 мин 33 с | 1 мин 53 с | 6 мин 8 с |

Контейнерный job занял 78 мин 2 с. Главная причина длительности этого холодного
прогона — подготовка зависимостей, а не компиляция собственного backend-кода.
Приоритет плана выше: доверенный прогрев master и проверка restore ≤3 минут,
затем сокращение повторного полного C++-анализа. Цели тёплой медианы нельзя
проверять по этому холодному прогону. Проверку компаратора исправляем без
отключения анализатора: лексикографическое сравнение через string_view без
создания копий перемещаемых std::string; тест максимальной группы дополнен
смешанным регистром имён эх и проверкой порядка.

### Исторический итог стабильного выпуска 1.0.4 — 27 октября 2026

[Release 40526217368](https://github.com/hashev/ffido/actions/runs/40526217368)
завершился успешно на master `4da3372d57ae9da50490d6187a4733a4a8596827`.
Опубликованы восемь пакетов, подписанный manifest, appcast и контейнер;
проверки Android 24/25/35 и все обязательные gates пройдены.
Конечный критический путь исполнения — **39,3 минуты**,
суммарное исполнение — **137,9 runner-minutes** (очередь учитывается отдельно).

| Backend | Native restore | Configure/build | C++ checks |
|---|---:|---:|---:|
| macOS ARM64 | 41 с | 98 с | 298 с |
| macOS Intel | 108 с | 248 с | 1206 с |
| Linux x86_64 | 45 с | 125 с | 660 с |

[Доверенный прогрев master 40507339452](https://github.com/hashev/ffido/actions/runs/40507339452)
завершился успешно: все четыре jobs прошли. В приведённом стабильном прогоне
restore на всех платформах уложился в целевые три минуты.
Дублирующий dev-Release того же SHA отменён, полный стабильный прогон сохранён.
На момент выпуска цель критического пути ≤20 минут не была достигнута:
основным этапом был полный C++-анализ Intel (20 мин 6 с).

Рекомендации того отчёта относятся к состоянию CI на 27 октября.
По состоянию на 16 ноября 2026 macOS Intel уже исключён из текущей матрицы,
а кеш C++-анализа реализован в `scripts/release/analysis_cache.py` и описан
в разделе «Кеши сборки и анализа». Он кеширует анализ целиком по ключу всех
значимых входов; кеш по отдельным единицам трансляции, предложенный тогда,
этим не подтверждается. Новые замеры следует оценивать по текущей матрице,
отдельно учитывая очередь, холодную сборку и тёплое восстановление.
clang-tidy, CTest и проверки публикации остаются обязательными.

Предшествующий [PR-прогон 40507354396](https://github.com/hashev/ffido/actions/runs/40507354396)
после смены базы собирал native-зависимости холодными и занял
**106,0 минуты / 338,6 runner-minutes** по итоговым данным jobs.
Единственный сбой упаковки macOS ARM — временный отказ hdiutil attach
«Resource temporarily unavailable»; повтор failed jobs прошёл без изменения
исходников. Предложенный тогда ограниченный повтор именно этой ошибки
монтирования в текущем `scripts/release/smoke.py` не реализован; этот эпизод
сам по себе не обосновывает автоматический повтор остальных ошибок.
Эти исторические результаты не являются медианой тёплых прогонов или
подтверждением проверок текущей версии.

## Разбор Play Protect: Pixel 6a, обновление 1.0.3 → 1.0.4 (2026-10-28)

Владелец подтвердил модель Pixel 6a и сценарий обновления из самого клиента
1.0.3 → 1.0.4. На предоставленном снимке Google Play Защита сообщает
«Вредоносное приложение заблокировано». Версия Android, канал, категория по
«Подробнее» и SHA-256 фактически устанавливаемого файла не получены; однозначно
сопоставить байты со скриншотом с официальным asset пока невозможно. Это ограничение,
а не доказательство подмены или ложного срабатывания. Подключённых устройств adb
на начало проверки нет; локальные AOSP API 24/25 не заменяют Pixel с активной защитой.

Официальный v1.0.4 имеет SHA-256
`3b5a867af40d60dad8d98dc63fbb21ccd8f0245563d04a6a2663bdeac3e6c39c`,
версию 1.0.4/build 1019 и commit `4da3372d57ae9da50490d6187a4733a4a8596827`.
Проверен apksigner (v2), постоянный RSA-4096 сертификат
`61f1f10c15f8d3724dfe19938f9923ed2878dd9c81113c90489aded29af3fbd0`,
minSdk 24/targetSdk 36, отсутствие debuggable/testOnly, ZIP-структура и packaged
identity. INTERNET и REQUEST_INSTALL_PACKAGES сопровождаются собственным
signature-разрешением AndroidX; SMS, accessibility и device admin отсутствуют.
Явного подтверждённого вредоносного дефекта данным аудитом не найдено. Это
ограниченный структурный анализ, не доказательство отсутствия вредоносного кода
и не замена проверки Play Protect.

### Аудит конечного APK и gate выпуска

`scripts/release/android_audit.py` использует установленные stable Android
build-tools (`apksigner`, `aapt`) и стандартную библиотеку Python. Команда требует
настоящий APK, JSON release identity и ожидаемый SHA-256 постоянного сертификата:

```sh
python3 scripts/release/android_audit.py \
  --apk /path/to/ffido-v1.0.4-client-android-universal.apk \
  --identity /path/to/identity.json \
  --certificate 61f1f10c15f8d3724dfe19938f9923ed2878dd9c81113c90489aded29af3fbd0
```

Нужны ANDROID_HOME и подходящий JAVA_HOME. При отсутствии инструментов проверка
завершается ошибкой; synthetic unit fixtures не считаются реальной проверкой APK.
Отчёт `<apk>.audit.json` содержит SHA-256/размер/имя конечного файла, identity,
сертификат, SDK, итоговые разрешения и компоненты, отладочные флаги и проверку
известных QA-маркеров в AOT/DEX и именах файлов. Поиск известных маркеров не
доказывает отсутствие произвольного постороннего кода. Baseline утверждён по
официальному APK v1.0.4; изменение разрешений/компонентов/SDK требует явного
пересмотра baseline с аудитом. Штатный exported ProfileInstallReceiver защищён
android.permission.DUMP и не считается открытым незащищённым receiver.

Публичный `package.py --public` проводит аудит конечного копируемого APK и
создаёт sidecar. `publish.py` требует sidecar, проверяет его identity, сертификат,
baseline и соответствие SHA-256/размера пакету до публикации. Release job передаёт
ANDROID_CERT_SHA256 и включает audit JSON в публичные файлы и SHA256SUMS.
Схема подписанного манифеста обновлений и клиент-серверный API не изменяются.
Отчёт всегда имеет `play_protect: not_checked` — CI не имитирует недоступный
публичный API антивирусной проверки.

### Раздельная приёмка установщика и Play Protect

Исторические записи выше о выборе Install without scanning подтверждают только
работу PackageInstaller и сохранение настроек/сессии. Они **не подтверждают**
успешное сканирование Play Protect. Поле `play_protect.status: not_checked` в
новых `scripts/update/test_android_flow.py` result.json отделяет fixture QA от
проверки защиты; APK B связан с ним SHA-256. Изолированные QA APK не отправляются
Google и не выдаются за публичные сборки. При предупреждении или блокировке
нужно записать результат, не отключать защиту и не засчитывать её как пройденную.

Отдельный ручной протокол для сертифицированного Pixel с включённой защитой:
чистая установка B, ручная установка A→B, встроенная установка A→B. Для каждого
записать дату, SHA-256 A/B, модель/Android, доступные версии Google Play services /
Play Store, канал, источник и исход (разрешено/предупреждение/блокировка/не проверено),
точный текст предупреждения и доступный код PackageInstaller. Не удалять рабочую
установку ради чистого сценария: использовать отдельное тестовое устройство или
профиль с синтетическими данными. ADB install и отсутствие GMS не заменяют этот
протокол. Результат сейчас: все три проверки Play Protect **не выполнены**.

Для запроса пересмотра подготовлен `docs/play-protect-appeal.md`; обращение не
отправлено. Нет оснований менять package ID/ключ, удалять встроенное обновление
или обещать, что снятие REQUEST_INSTALL_PACKAGES устранит классификацию.

### Сравнение официальных 1.0.3 и 1.0.4

Оба APK скачаны из GitHub Releases и проходят новый аудит с постоянным сертификатом.
Это сравнение официальных кандидатов A/B; совпадение с файлом на Pixel пока не доказано.

| Поле | v1.0.3 | v1.0.4 |
|---|---|---|
| versionCode | 1016 | 1019 |
| Размер | 55 587 525 | 55 620 341 |
| SHA-256 | `693f3de7d971990ad3dd20658f7257896e390fc97ba9a6756f0e7a3c0bcb9e3c` | `3b5a867af40d60dad8d98dc63fbb21ccd8f0245563d04a6a2663bdeac3e6c39c` |
| Commit | `835af21fb1f5fe26c68474c369c13339de1cc880` | `4da3372d57ae9da50490d6187a4733a4a8596827` |
| SDK, permissions, components, certificate | Совпадают | Совпадают |
| debug/testOnly/известные QA-маркеры | Отсутствуют | Отсутствуют |

Для arm64-v8a SHA-256 `libflutter.so`, `libdartjni.so` и
`libdatastore_shared_counter.so` совпадают; `libapp.so` отличается, что ожидаемо
при изменении Dart-приложения. Diff тегов не показывает изменения Android updater,
manifest, dependency lock и правил package.py. Не найдено подтверждения, что
блокировка вызвана новым разрешением или сменой SDK/сертификата в 1.0.4.
Зависимость от облачной классификации или содержимого AOT остаётся гипотезой.

Реальная fixture B из нового Android QA распознаётся `contains_qa()` по маркерам
внутри AOT, в отличие от обычного официального APK. Это дополнительно проверяет,
что release gate различает известный QA entrypoint и production entrypoint.

### Реализация и доступные проверки изменения

Реализованы: аудит подписанного конечного APK и проверка sidecar в publication;
различимые исходы отмены/запрета/ошибки; сохранение результата receiver при отсутствии
Flutter engine; восстановление активной сессии, отмены и успешной замены APK после
перезапуска. Успех после замены определяется по совпадению установленного build
с предварительно проверенным targetVersion, а не по отсутствию session/callback.
Сырой EXTRA_STATUS_MESSAGE не передаётся пользователю. Неизвестный результат не
превращается в антивирусный диагноз. Сведения о target в диагностике берутся из
проверенного манифеста; SHA-256 там — ожидаемая сумма пакета из этого манифеста.

Финальные результаты 2026-10-28:

- Flutter 3.47.7 / Dart 3.13.5, `flutter pub get`: успешно, lockfile не изменён.
  Системный Flutter 3.41.6 не подходит по SDK constraint; использован уже
  установленный проектный SDK без обновления инструментов.
- `flutter analyze --no-pub`: без замечаний. Полный `flutter test --no-pub`:
  306 успешно, 2 пропуска из-за незаданных FFIDO_E2E_BACKEND/FFIDO_TEST_HPT.
  После сборки backend оба пропущенных e2e отдельно прошли с реальными fidoback/HPT,
  OpenSSL 3 в PATH и синтетическими данными (2/2). Новые тесты проверяют отмену, permission denial,
  блокировку, ошибку, неизвестный исход, pending→terminal через native callback,
  восстановление сводки без приватных полей и её показ только по действию пользователя;
  stale result не прерывает новую активную загрузку.
- Release Python unittest discover: 92 успешно. Updater unittest discover:
  64 успешно. `py_compile` затронутых Python-модулей успешен.
- Настоящие официальные APK v1.0.3 и v1.0.4 прошли новый audit CLI, включая
  declared signature permission. Проверен QA-маркер в AOT настоящей fixture B.
  Отчёты сохранены локально в `build/play-protect/audit-v1.0.3.json` и
  `build/play-protect/audit-v1.0.4.json`, APK/секреты в Git не добавлены.
- Обычный main-target Android release собран: `flutter build apk --release
  --no-pub --build-name=1.0.4 --build-number=1020`. Это локальная сборка с debug
  сертификатом, не публичный выпуск и не доказательство приёмки Play Protect.
  После fixture QA восстановлен обычный main-target выход Flutter.
- На одноразовых AOSP arm64 API 24 и API 25 новые release fixtures A 41001→B 41002
  прошли системное подтверждение, отмену, восстановление отмены после SIGKILL
  процесса, отказы чужой подписи/пакета/равного и меньшего build. После установки B
  восстановлен `success`, сохранены SharedPreferences и SecureSessionStore.
  Результаты: `build/play-protect/qa-api24-verified/result.json` и
  `build/play-protect/qa-api25-verified/result.json`. Оба используют одноразовый
  QA-сертификат; `play_protect.status` явно `not_checked`.
- Корневые CMake configure/build выполнены. Первый CTest без FFIDO_TEST_HPT
  пропустил 5 HPT-зависимых тестов. Найден существующий native HPT в
  `build/publication-deps/prefix/bin/hpt`; полный повтор с этим FFIDO_TEST_HPT
  прошёл 378/378 без пропусков. В сборке есть прежнее предупреждение nodiscard
  в `apps/backend/tests/integration/test_process.cpp:244`; этот файл не менялся.
- `openspec validate investigate-android-play-protect --strict` и проверка diff:
  успешно. Секреты, рабочие FTN-данные, APK и сборочные кеши не добавлены в Git.

Первые попытки нового process-restart QA не засчитаны: `am kill` сохранял процесс
с ожидающим установщиком, затем условие проверки PID в adb shell было неверно
закавычено. Исправлен runner, состояние установщика очищено на одноразовом эмуляторе,
полные финальные прогоны повторены успешно. Это сбои нового тестового сценария,
а не результаты Play Protect.

Дополнительный тест остановки процесса включается явно `--process-restart` и
требует rootable **одноразовый эмулятор**. Он использует SIGKILL без force-stop,
чтобы сохранить доставку callback приватному receiver. Обычный fixture QA не
требует root. Пример после подготовки fixtures:

```sh
python3 scripts/update/test_android_flow.py \
  --sdk "$ANDROID_HOME" --serial emulator-5580 \
  --fixtures build/play-protect/fixtures-final --process-restart \
  --directory build/play-protect/qa-new-run
```

Ограничения: локального образа API 35 нет, CI-матрица API 24/25/35 на текущем
неопубликованном diff не запускалась. Нет подключённого сертифицированного Pixel,
не получены Android/канал/категория «Подробнее» и SHA-256 файла на устройстве.
Финальная production-подпись и Play Protect для нового APK не проверялись,
новый публичный выпуск не создавался. Поэтому задачи 1.3, 5.1 (частично) и 5.2
остаются открыты; результат Google не объявляется исправленным. Коммит,
публикация, апелляция и архивирование не выполнялись.

## Tagline/Origin и APK для Pixel 6a — 28.10.2026

Продолжение `investigate-android-play-protect`; результаты ниже дополняют прежний
аудит 1.0.3→1.0.4 и заменяют прежнее ограничение о недоступности release-ключа.
Tagline — именно строка после `---`. Автоматические значения: `FFIDO 1.0.5`
и `https://github.com/hashev/ffido`. Overrides сохраняются локально в существующем
хранилище текущего профиля; сохранение не требует входа или переподключения.
Пустой ввод/reset удаляют override, автоматическая версия следует обновлениям.
Несохранённые поля учитываются защитой выхода для обновления.

Новый сервер объявляет `supports_message_footer` в Login/RestoreSession;
необязательный `MessageFooter` добавлен без изменения прежних номеров полей.
Старый клиент сохраняет прежний footer и отпечатки операций. Новый клиент со
старым сервером и defaults использует прежний запрос с предупреждением;
явные overrides отклоняются до RPC, редактор остаётся открыт. Новый сервер
не добавляет эховый footer в netmail/local. Адрес берётся из подтверждённого
серверного профиля. Для пользовательского оформления нужен также обновлённый
бэкенд: установка только APK не обновляет сервер.

Проверки реализации:

- `flutter pub get`, `flutter analyze --no-pub`: успешно (Flutter 3.47.7).
- `flutter test --no-pub`: 315 успешно, 2 optional E2E пропущены штатно.
- Оба optional E2E отдельно с `FFIDO_E2E_BACKEND` и `FFIDO_TEST_HPT`: 2 успешно;
  сохранённые Flutter-настройки переданы настоящим gRPC-запросом, прочитанный
  JAM содержит custom Tagline/Origin и серверный адрес; netmail без echo footer.
- Корневые CMake configure/build и CTest с настоящим HPT: 380 успешно.
  Проверены управляющие символы, UTF-8/CP866, 256 байт, Н→H, конфликт raw footer,
  сохранение снимка при частичном crosspost и перезапуске, UUE recovery на
  стадиях append/commit без дублирования, прежние операции без нового поля.
- Unit/widget-проверки: defaults/upgrade/override/reset, профильные preferences,
  валидация и защита несохранённых полей; снимок обычной отправки/crosspost/UUE,
  старый сервер и отказ до RPC. Действующие проверки редактора охватывают
  обычную отправку, ответ, пересылку и сохранение черновика при ошибке.
- Python release: 92 успешно; update: 64 успешно, в существующем
  `build/update-venv` с зависимостями `scripts/update/requirements.txt`.
- Генерация protobuf `tools/proto/generate.sh --check`, Dart и C++ format checks:
  успешно. Использованы штатные версии зависимостей, обновлений toolchain нет.

Обычный universal main-target APK: `build/pixel6a/ffido-1.0.5-1020.apk`.
VersionCode 1020 выше опубликованного 1.0.4/1019 и известной установленной
версии владельца; QA-коды 41001/41002 не используются для этого APK.
Встроенная identity 1.0.5/1020 согласована с pubspec и общей release identity;
локальный dev tag не является опубликованным релизом. SHA в identity — базовый
HEAD; сборка содержит незакоммиченный diff. Фактические исходники фиксируются
в `build/pixel6a/source-tree.json` и `source.patch`, а не приписываются чистому HEAD.
Постоянный сертификат SHA-256:
`61f1f10c15f8d3724dfe19938f9923ed2878dd9c81113c90489aded29af3fbd0`.
Ключ/пароли прочитаны из внешней локальной директории и не копировались в Git.
`apksigner verify` и `scripts/release/android_audit.py` успешно проверили конечный
APK: прежний application ID/сертификат, versionCode, release manifest, три ABI,
identity, отсутствие QA entrypoint; audit JSON связан с файлом его SHA-256.

Play Protect для конечного APK пока `not_checked`: сертифицированный Pixel 6a
не подключён, категория предупреждения и хеш исходного файла неизвестны.
Успешные тесты установщика не доказывают изменение внешнего verdict Google.
Коммит, публикация, отправка апелляции и архивирование не выполнялись.

### Повторная Android-матрица после добавления footer

Свежие release fixtures собраны из текущего diff штатным
`scripts/update/test_android_flow.py --prepare-only` и использованы с
`--fixtures build/footer-api35-fixtures --process-restart`.
Результаты: `build/footer-api24-run/result.json`, `build/footer-api25-run/result.json`,
`build/footer-api35-run/result.json`. На всех трёх API успешно выполнены
системный PackageInstaller A/41001→B/41002, отмена, восстановление отмены
после kill процесса, отказы чужому ключу/пакету/равному/меньшему build,
восстановление успеха после замены пакета; обычные preferences, Tagline/Origin
и защищённая сессия сохранились. На API 35 также проверен отказ разрешения
установки из данного источника. Результат Play Protect у всех `not_checked`.

API 35: Android 15, Google APIs arm64-v8a revision 9 (extension 13), AVD
`ffido_footer_api35`, серийный номер `emulator-5584`, без окна, software GPU.
Образ получен из официального `sys-img2-3.xml` Google:
`https://dl.google.com/android/repository/sys-img/google_apis/arm64-v8a-35_r09.zip`,
SHA-1 архива `16f5bceca236b2737008977c4aaf826e46a8de7d` проверен перед установкой.
Первый медленный запрос sdkmanager остановлен; архив скачан частями,
собран и проверен целиком. Это локальная arm64-проверка настоящего API 35,
не запуск удалённой CI x86_64-матрицы и не замена её API 36.

Дополнительно на том же API 35 проверено `adb install` официального
v1.0.4/1019 и `adb install -r` конечного постоянного release APK 1.0.5/1020:
оба Success, PackageManager показывает повышение versionCode до 1020.
Этот дополнительный smoke подтверждает совместимость подписи конечного APK;
встроенный self-update отдельно проверен выше QA-пакетами. Отчёт:
`build/pixel6a/api35-production-replacement.json`.

SHA-256 конечного APK:
`6a9988fd1f473e0ae4e6f260ea3b6dd3a0343a902053aac0a1fc6a0e240ed009`.
Локальный комплект `build/pixel6a/` содержит APK, `.audit.json`, `SHA256SUMS`,
identity, результаты эмуляторов, source tree и инструкцию проверки на Pixel.
`git diff --check` и `openspec validate investigate-android-play-protect --strict`
успешны. Открыты только 1.3/5.2: приёмка Google Play Protect владельцем на
сертифицированном устройстве, включая чистую/ручную/встроенную установку.

### Приёмка владельцем и закрытие изменения

28.10.2026 владелец подтвердил успешное обновление до 1.0.5/1020 на Pixel 6a, затем явно поручил считать задачи 1.3 и 5.2 выполненными и архивировать изменение. Закрытие основано на его приёмке. Отдельные протоколы чистой/ручной/встроенной установки и подробный verdict Play Protect не предоставлены; автоматизированные отчёты сохраняют фактически измеренные результаты.

### Исправления по первому CI выпуска 1.0.5

PR #18, прогон 40653661376 выявил зависимость консольного Dart gRPC smoke от
Flutter services через новые настройки footer. Чтение Flutter preferences
отделено от транспорта и снимка операции условным импортом: приложение
продолжает использовать профильные настройки, standalone Dart tools не имеют
Flutter-профиля и сохраняют прежние запросы без оформления. Локально
`dart compile kernel tool/native_acceptance.dart` и настоящий
`scripts/check_acceptance.py --native-only` с TLS backend проходят.
`flutter analyze --no-pub` без замечаний, все 315 Flutter-тестов проходят.

В API 35 CI начальный QA-маркер присутствовал, но secure session и footer
отсутствовали ещё до первой попытки обновления. Runner теперь явно очищает
данные только свежей установки A на выбранном disposable-эмуляторе. Проверки
сохранности данных между A/B и после перезапуска не ослаблены. Повтор со свежими
release fixtures на локальном API 35 прошёл целиком, включая отказ разрешения,
отмену, kill процесса, негативные проверки подписи/пакета/build и успешное A→B;
Tagline/Origin и защищённая сессия сохранились. Update Python: 64 теста успешно.

### Уточнение аудита сертификата и выпуск 1.0.6

Стабильный прогон v1.0.5 (40658812708) остановил публикацию на новом аудите.
Предшествующая проверка подписи в package.py прошла; ошибка оказалась в
распознавании вывода apksigner. Проверенный официальный Linux build-tools
37.0.0 воспроизводит её на уже принятом APK: вместо `Signer #1` выводится
`V2 Signer:` с тем же постоянным SHA-256. Архив build-tools_r37_linux.zip
сверен с официальным repository2-3.xml: SHA-1
`70954e99f4c3d9d46ee70fa32624672fe7cd6ebe`.

Аудит поддерживает нумерованный, versioned и SDK-scoped вывод. Все сертификаты
подписантов обязаны совпасть с постоянным fingerprint; чужой сертификат в
любом SDK-диапазоне, отсутствующий/непонятный вывод и debug отклоняются.
Source stamp не подменяет подпись приложения. Release Python: 93 теста успешно,
включая новые негативные случаи. Полный аудит настоящего APK с официальным
Linux apksigner 37.0.0 и локальным aapt прошёл.

Тег v1.0.5 сохранён без перемещения. Для исправленного выпуска версия повышена
до 1.0.6; новые публичные пакеты будут привязаны к новому проверенному коммиту.

## Ссылки и изображения в письмах, 28 октября 2026

Изменение `add-message-links-and-image-previews` относится только к клиенту.
Сохранены тело/копирование/FTN-цитаты, редактор, UUE и серверный контракт.
Используется Flutter 3.47.7 / Dart 3.13.5; `url_launcher` 6.3.3,
`share_plus` 13.3.1. Существующий `path_provider` 2.1.6 стал прямой зависимостью
для управляемых временных desktop share-файлов; его версия не обновлялась.
Android использует отдельный channel `org.ffido/images`, собственный закрытый
`ImageFileProvider` и только READ grant. Android provider/receiver share_plus и неиспользуемая WebViewActivity
url_launcher удалены manifest merger-правилами, storage permissions не добавлены.

### Реальная приёмка изображений

| Среда | Результат |
|---|---|
| Android API 24, `ffido_update_api24` / `emulator-5580` | Внешний Chromium WebView Browser Tester; URL с app association не попал в QA handler; fullscreen, два системных chooser, content URI, MIME/байты, read-only, отмена и возврат — PASS |
| Android API 25, `ffido_update_api25` / `emulator-5582` | Та же матрица — PASS |
| Android API 35, `ffido_footer_api35` / `emulator-5584` | Внешний Chrome вместо app-link handler; та же матрица, реальная очистка просроченного каталога при запуске — PASS |
| macOS | Настоящий share popover показал PNG, 70 Б; отменён без сообщения об успехе. Системный save panel сохранил файл с точными байтами — PASS |
| Chrome на macOS, Web | Preview/fullscreen; Web Share в этой среде недоступен, показано действие сохранения. Явное сохранение/download создало точный PNG — PASS |
| Windows / Linux desktop | Native GUI и соответствующий Flutter host SDK недоступны на этом Darwin host; реальные системные действия и native-сборки не проверялись. Mock-тесты не считаются такой приёмкой |
| iOS | Системные действия на iOS не проверялись |

Тестовый PNG имеет SHA-256
`4ff6ab670a58c14270e034e2090d9a432caa263a14e0a25785386b0c12f880b5`.
QA receiver проверяет MIME `image/png`, content URI собственного provider,
отсутствие WRITE grant и невозможность открытия `rw`. Для второй отправки
проверяет отложенное чтение первого файла через удерживаемый получателем
дескриптор; дополнительно sender `run-as` подтверждает, что исходный файл не
удалён. Activity-scoped URI grant закономерно заканчивается при закрытии
Activity получателя; бессрочное разрешение не выдаётся. TTL проверен реальным
файлом на API 35 и unit-тестом desktop cache. В API 24/25 штатный toybox `touch`
возвращает EOVERFLOW при установке старой даты, поэтому timestamp fixture
там не используется и `ttlCleanup` в отчёте равен false.

Команды из корня (пути SDK/Java/Flutter заменяются локальными эквивалентами):

```sh
cd apps/frontend
flutter build apk --debug --no-pub --target tool/image_preview_qa.dart
cd ../..
mkdir -p build/image-qa
cp apps/frontend/build/app/outputs/flutter-apk/app-debug.apk build/image-qa/ffido-image-qa.apk
python3 scripts/media/android_acceptance.py --directory build/image-qa
python3 scripts/media/android_acceptance.py --receiver build/image-qa/receiver.apk --serial emulator-5580 --apk build/image-qa/ffido-image-qa.apk
python3 scripts/media/android_acceptance.py --receiver build/image-qa/receiver.apk --serial emulator-5582 --apk build/image-qa/ffido-image-qa.apk
python3 scripts/media/android_acceptance.py --receiver build/image-qa/receiver.apk --serial emulator-5584 --apk build/image-qa/ffido-image-qa.apk
```

Используются только выделенные disposable AVD: runner очищает QA receiver,
останавливает FFIDO, устанавливает app-link preference и создаёт тестовые cache
файлы. При конфликте подписи удалить FFIDO только на выбранном QA-эмуляторе
перед установкой. Receiver собирается отдельно из `scripts/media/qa_receiver/`;
его классы, manifest и marker `FFIDO_IMAGE_QA` не должны попадать в main APK.
Отчёты сохраняются в игнорируемый `build/image-qa/emulator-*.json`.

Для desktop/Web QA entrypoint — `tool/image_preview_qa.dart` с локальным
fixture transport без FFIDO backend. На Web проверялась release-сборка с
`--no-web-resources-cdn` и localhost HTTP server: CDN Flutter-ресурсов был
недоступен из браузера; сетевые защиты не отключались. Такой fixture проверяет
реальный viewer/share/save, но не заменяет unit/native HTTP/TLS/CORS-проверки.

### Итоговые проверки

Пройдены `flutter pub get`, `flutter analyze --no-pub`, форматирование,
полный прогон 342 Flutter-тестов с включёнными native E2E, отдельно два
E2E-сценария private areas / point mailboxes с реальным локальным backend и HPT,
standalone `dart compile kernel tool/native_acceptance.dart` и native Dart
acceptance (включая TLS/ALPN и отказ неавторизованного доступа).
Включены portrait 2000×4000 → thumbnail 500×1000, дубликаты между
UUE-фрагментами/raw, прежняя прокрутка без новых RPC, доступные имена ссылок,
защита от активации ссылки клавишей Space при фокусе на выделяемом тексте и
сохранение апострофов внутри URL. Корневой `scripts/check_dart.py --check`
проверил 128 handwritten Dart-файлов без изменений.
Python release — 95 тестов, updater — 64 теста, все PASS.

Повторная матрица обновления A 41001 → B 41002 после подключения плагинов
пройдена на API 24/25/35. Проверены системный installer и отмена, запрет чужого
ключа/ID, равной и меньшей версии, сохранение preferences, secure session и
footer preferences; на API 35 также отказ и выдача разрешения установки.
Это изолированные release fixtures с одним временным сертификатом, не проверка
Play Protect на сертифицированном устройстве. Отчёты —
`build/image-update-final-api24/result.json`, `...api25/result.json`,
`...api35/result.json`; fixture APK не публикуются.
Коды возврата разделены: save 7421, updater permission 7422, image share 7430.
Финальный image QA APK с этим кодом прошёл share-матрицу на всех трёх API.

Обычные main-target release-сборки Android, macOS и Web — PASS. Для Android
проверена постоянная release-подпись, universal ABI, min API 24 / target 36,
отсутствие QA marker/receiver/entrypoint, точные permissions/components,
закрытый image provider и единственный путь `image-share/`. Аудит следует
resource ID provider, проверяя XML каждой конфигурации: R8 может переименовать
файл в `res/XH.xml`. Чужие корни, компоненты и storage permissions отвергаются;
негативные тесты аудита сохранены.
Локальный main APK и отчёт — `build/image-qa/ffido-main-release.apk` и
`ffido-main-release.apk.audit.json`; identity непубликуемая (`stable: false`),
версия осталась 1.0.6/1023. Версия не повышалась, коммит и публикация не выполнялись.
SHA-256 конечного main APK: `c522b17f7fd148ec67c8766962659b3ae07b5cfba94a11b50d862afe07729801`.
OpenSpec strict и итоговый diff проверены; backend/proto и рабочие базы не менялись.


## 2026-11-01: поиск писем с подсветкой

Изменение `add-message-search-highlighting` проверено локально на macOS:

- Flutter 3.47.7: `flutter pub get`, `flutter analyze --no-pub` — успешно;
  полный `flutter test --no-pub` — 481 passed, 2 штатных skipped.
  После уточнения переключения UUE повторены 16 тестов отображения/UUE — успешно.
- Корневая Debug CMake-сборка — успешно. Полный CTest — 401 тест,
  396 passed, 5 skipped: RealHptPackExportsNetmailAndEchoButNeverLocal,
  HptRoundTripAndConcurrentExportWithSharedWrapper, HptRoutingFixtures,
  PointMailboxCycle, PointMailboxCycleMapped. Для этих проверок здесь недоступно
  требуемое внешнее HPT-окружение; они не считаются выполненными.
- Новый RPC увеличил поверхность сервиса с 26 до 27 методов; контрактный тест
  обновлён с сохранением проверок доверенной идентичности и дополнен FindMessage.
- Проверены серверное сопоставление, CP866 aliases/default/CHRS/override,
  UTF-16 после emoji, оба порядка, все поля, отсутствие замыкания, прочитанность,
  история/позиция, отмена, права read-only и изоляция личных ящиков.
- Widget-тесты проверяют Ctrl+F/F6, режимы, повтор/сброс, старый сервер, ошибки,
  отмену/смену сессии, ссылки/цитаты/копирование, скрытый UUE и доступ к вложениям,
  изображение перед совпадением, окна 390/1100 px и масштаб текста 1.5.
- `tools/proto/generate.sh --check`, строгая валидация OpenSpec и проверка
  форматирования C++ — успешно. Clang-tidy выполнен для 52 translation units;
  найденное приведение неизвестного enum в новом негативном тесте заменено
  protobuf reflection, повторная проверка этого translation unit прошла.

Повторяемая сквозная проверка с настоящими Dart ApiClient и TLS backend:

```sh
# В PATH должны быть закреплённый SDK Flutter/Dart и protoc проекта.
python3 scripts/check_message_search.py
```

Скрипт создаёт и удаляет собственный временный каталог с TLS, HPT-конфигурацией,
учётными данными, SQLite и JAM. Рабочие базы не используются. Проверяются CP866 и
UTF-8, точность диапазонов, переход от первого к последнему совпадению через
512 писем, конец без замыкания, прочитанность всех страниц и отмена запроса.
В последнем локальном прогоне переход CP866 занял 277 мс, UTF-8 — 2 мс,
отмена — 6 мс. Это измерение тестового окружения, не гарантия времени на других
базах. Реальные Android/Windows/Linux устройства и ручная визуальная приёмка
настольного приложения в рамках этой проверки не запускались.

## 2026-11-02: ответ в другую область

Изменение `add-cross-area-replies` проверено локально на macOS с Flutter 3.47.7:

- Из `apps/frontend`: `flutter pub get` — успешно, зависимости не обновлялись;
  `flutter analyze --no-pub` — без замечаний; полный `flutter test --no-pub` —
  522 passed, 2 штатных skipped. Команды запущены с `CI=true` и
  `--no-version-check` для исключения сетевой проверки версии SDK.
  После усиления проверки очистки заранее заполненного кеша повторены все
  22 новых теста межобластного редактора — успешно, анализатор также чист.
- Проверены полный свежий каталог (включая вторую страницу и отказ кеша),
  0/1/несколько ящиков, write-only JAM, исключение служебных областей,
  локальный поиск, отмена и смена сессии. Новый режим работает из read-only эхи;
  старые ответы, пересылка, поиск, шаблоны и кросспостинг прошли общий прогон.
- Проверены адрес автора исходного письма, Re:, Unicode/вложенные цитаты,
  ручное исправление адресата, quoted/reply и net/echo в шаблоне, явный пустой
  шаблон, однократное применение и сохранение текста/темы/адресата/файла.
  Netmail → Echo требует подтверждения с именем эхи; отмена сохраняет Netmail.
  Смена сессии закрывает и редактор, и открытое подтверждение аудитории.
- Проверены отзыв прав, удаление/изменение типа назначения, ошибка сети,
  серверные отказы AKA/кодировки, отсутствие автоматического переназначения,
  неизменный operation_id/запрос при неопределённом результате и новый ключ
  после допустимой смены назначения. UUE в Netmail и Echo проверен с пустым
  родителем, адресной проверкой до upload и повтором без повторной загрузки.
- Интерфейс редактора и доступность действий проверены widget-тестами при
  ширине 390 и 1280 px; исправлено переполнение длинного действия на узком экране.
  Ручная визуальная приёмка и реальные Android/Windows/Linux устройства не запускались.
- Корневые `cmake -S . -B build/backend -DCMAKE_BUILD_TYPE=Debug`,
  `cmake --build build/backend --parallel 4`, `ctest --test-dir build/backend
  --output-on-failure` — успешно: 402 теста, 397 passed, 5 skipped. Пропущены
  RealHptPackExportsNetmailAndEchoButNeverLocal, HptRoundTripAndConcurrentExportWithSharedWrapper,
  HptRoutingFixtures, PointMailboxCycle, PointMailboxCycleMapped: требуемое
  внешнее HPT-окружение не настроено, эти сценарии не считаются выполненными.
  При полной пересборке виден прежний nodiscard warning в неизменённом
  `test_process.cpp:244`; новый тест собирается без новых предупреждений.
- `python3 scripts/check_cpp.py --format-check` — успешно; clang-tidy по
  compile_commands для изменённого `test_private_areas.cpp` — успешно
  (диагностика системных заголовков отфильтрована существующей конфигурацией).
  Новый серверный тест подтверждает самостоятельные ответы в другой эхе и
  своём ящике, профиль/адрес, Netmail-атрибуты, исходящую копию и outbox intent,
  запрет чужого ящика, неизменность исходного JAM-заголовка/тела и сохранение
  родителя/FTN REPLY для обычного ответа.

Повторяемая сквозная проверка (с закреплённым Dart в PATH):

```sh
python3 scripts/check_cross_area_replies.py
```

PASS: настоящий Dart ApiClient → TLS backend на временных JAM/SQLite/ящиках
поинтов. Проверены Echo → свой Netmail и Echo → другая Echo, автор/адресат,
цитата, отсутствие Netmail у отдельного пользователя, самостоятельная цепочка,
одинаковый результат и отсутствие дубликата после отброшенного первого
подтверждения. Это моделирование потери подтверждения; NetworkException и
блокировка редактирования проверяются отдельно widget-тестом. Независимый JAM
oracle проверяет пустой локальный parent/FTN REPLY и количество записей;
рабочие базы и внешняя доставка не используются.

`openspec validate add-cross-area-replies --strict` и `git diff --check` — PASS.
Итоговый diff проверен: протокол, bindings, зависимости и рабочие базы не менялись,
секреты и сборочные файлы не добавлены. Архивация, коммит и публикация не выполнялись.

## 2026-11-02: настольные горячие клавиши и справка

Изменение `add-desktop-shortcuts-help`:

- Flutter 3.47.7, из `apps/frontend/`: `flutter pub get` — PASS,
  зависимости не обновлялись; `flutter analyze --no-pub` — без замечаний;
  полный `flutter test --no-pub` после окончательного исправления —
  569 passed, 2 штатных skipped; focused регрессионный прогон — 30 passed. Команды выполнялись
  с `CI=true` и `--no-version-check`, чтобы SDK не проверял версию по сети.
- Реестр протестирован для всех TargetPlatform и Web; widget-тесты проверяют
  Windows/Linux/macOS через platform overrides, Android/iOS — отрицательно.
  Русская раскладка проверена событиями с кириллическим logicalKey и физической
  латинской позицией (для raw event simulator используется macOS wire map,
  допускающий Unicode; выбранная UI-платформа остаётся Windows/Linux/macOS).
- Отдельный запуск в настоящем Chrome — PASS:
  `flutter test --no-pub --platform chrome test/widgets/web_shortcuts_test.dart`.
  Новые команды в Web не активны, прежние Ctrl+F/F6 работают.
- Проверены непрочитанные через страницы и следующую эху, исчерпание/ошибка,
  запрет команды в Netmail/local/service/цепочках, обычный ответ с родителем,
  входящий/исходящий Netmail, новый черновик, возврат к списку/personalMailbox,
  read-only, busy и смена сессии. Общий прогон включает прежний поиск, UUE,
  шаблоны, кросспостинг и межобластные ответы.
- Проверены блокировка фонового читателя в редакторе, поиске, выборе назначения,
  подтверждении публичности и настоящем ExternalImageViewer; удержание клавиши
  не повторяет действие. Ручной UUE-файл и текст не меняются/не отправляются.
- Справка проверена без сети, кнопкой/F1, с причинами недоступности и общей
  таблицей сочетаний; Escape/закрытие возвращают фокус и прежнее выделение
  поля без повторной генерации шаблона. Проверены 390/1280 px, text scale 1.7,
  обе темы. Исправлено macOS select-all при восстановлении фокуса поля.
- Для нативной приёмки собран и запущен изолированный macOS-стенд с FakeTransport,
  синтетическими письмами и preferences только в памяти:
  `flutter run -d macos -t test/support/desktop_shortcuts_smoke.dart`.
  Проверены настоящие F1, F6 и Escape через интерфейс приложения: открываются
  справка/поиск, закрываются диалоги. Сборка показывает прежнюю рекомендацию
  Flutter о CocoaPods/SwiftPM; toolchain и Podfile не менялись.
- Автоматизация macOS передаёт букву сочетания Cmd без Meta в HardwareKeyboard;
  ручные нажатия пользователя зафиксированы логом: U/R/N/L/F приходят с
  Meta=true и активным маршрутом. Пользователь предварительно подтвердил U/R/N;
  неясный результат L/F проверен дополнительно на нативном стенде.
- В стенд добавлены диагностика переходов экрана и повтор потока Flutter-событий
  через PlatformDispatcher (только в тестовом fixture, без логирования в приложении):
  `flutter run --no-pub -d macos -t test/support/desktop_shortcuts_smoke.dart
  --dart-define=FFIDO_SHORTCUTS_REPLAY=true`. Это повтор уже полученных событий
  внутри Flutter, а не автоматизация физической доставки Cmd со стороны ОС.
  PASS без исключений: unread `message-list → message`, list `message → message-list`,
  search `message-list → search-dialog`; цикл повторён с кириллическими logicalKey.
  Открытый диалог поиска дополнительно подтверждён снимком нативного окна.
- Найдена и исправлена блокировка команд после фокусировки выделяемого текста
  письма: SelectableText использует read-only EditableText, который прежде
  ошибочно считался полем ввода. Регрессионный widget-тест фокусирует настоящий
  текст письма и проверяет поиск и возврат; нативный replay проверяет возврат
  при том же фокусе. Редактируемые поля по-прежнему блокируют команды читателя.
- Реальные Windows/Linux рабочие станции недоступны. Переключение системной
  русской раскладки и F1/Fn на физической клавиатуре отдельно не подтверждены;
  кириллические события проверены автоматически в widget-тестах и нативном replay.
- `openspec validate add-desktop-shortcuts-help --strict` и `git diff --check`
  — PASS. Проверен diff относительно сохранённого рабочего состояния:
  предыдущие межобластные ответы сохранены, новый код не меняет backend,
  протокол/bindings, зависимости или реальные пользовательские данные.
  Коммит, публикация и архивация не выполнялись.

## Технические данные письма — 2026-11-02

Изменение `add-message-technical-data`: отдельный GetMessageTechnicalData и
читающий raw metadata путь JAM; модель/отчёт/диалог Flutter, вход из строки
списка без открытия тела и из меню открытого письма. Предыдущие незакоммиченные
изменения межобластных ответов и горячих клавиш сохранены.

Проверки:

- Flutter 3.47.7: `flutter pub get`, `flutter analyze --no-pub` — без замечаний;
  `flutter test --no-pub` — **593 PASS, 2 SKIP** (существующие browser-only тесты).
  Включены поиск, непрочитанные, шаблоны, UUE, горячие клавиши, обычные и
  межобластные ответы. После уточнения проверки длинного поля повторно проверен
  отдельный набор виджетов диагностики.
- Модель/API/repository: точный reference, обе uint32 маски, неизменяемые исходные
  bytes, пустые/отсутствующие значения, статус кодировки, malformed response,
  auth, bounded read retry, deadline, cancellation, epoch и UNIMPLEMENTED.
- UI: все типы областей, read-only/запрет чтения/unsupported, непрочитанная строка
  без GetMessage, исходный читатель после закрытия, блокировка фоновых команд и
  Escape, loading/retry/access denied, очистка/поздний ответ при смене сессии,
  копирование точного отчёта. Светлая/тёмная тема, 390/1280 px, text scale 1.5,
  список 8192 пустых подполей (ровно 64 KiB), длинное бинарное поле 64000 bytes.
- Корневые CMake configure/build — PASS. Полный CTest: **409 сценариев,
  404 PASS, 5 SKIP**, без отказов. Пропуски требуют внешнего HPT:
  RealHptPackExportsNetmailAndEchoButNeverLocal,
  HptRoundTripAndConcurrentExportWithSharedWrapper, HptRoutingFixtures,
  PointMailboxCycle, PointMailboxCycleMapped. Это не результаты PASS.
- Focused CTest после добавления проверки oversized RPC: **16/16 PASS**;
  raw metadata/контракт/права/кодировки/TLS gRPC. Старые поля protobuf не
  перенумерованы; бинарный roundtrip сохраняет NUL/0xFF, high ID, повторы и пустые
  поля. Независимый JAM wire oracle сверяет обе маски и bytes.
- Scoped C++ format-check — PASS; clang-tidy — **101 файл / 52 translation units**,
  без новых диагностик. Известные предупреждения сторонних заголовков подавлены
  штатными фильтрами; прежний nodiscard в test_process.cpp:244 не менялся.
  После дополнения test_grpc.cpp его clang-tidy повторён отдельно.
- `tools/proto/generate.sh --check` — PASS. C++ bindings сгенерированы CMake;
  Dart bindings совпадают со штатным генератором.
- `PATH=/Users/yurik/development/flutter-3.47.7/bin:$PATH python3
  scripts/check_message_technical_data.py` — PASS: настоящий Dart ApiClient и
  MessageRepository → TLS gRPC backend; тот же RPC через TLS Envoy gRPC-Web
  (локальный Docker image envoyproxy/envoy:v1.29.0, конфигурация штатного gateway,
  Origin, Bearer, бинарные data/trailer frames). Семь независимых JAM fixtures:
  внешний REPLY без родителя, CP866/UTF-8/default/unknown/conflicting CHRS и
  KOI8-R override, недекодируемое UTF-8 тело, повторы, NUL/0xFF/CR/LF/TAB/ESC,
  high-ID empty field, обе маски и чужой личный ящик. Повторные запросы не меняют
  **ни одного JAM byte и полного SQLite iterdump** (включая историю, персональные
  отметки, позиции и счётчики). Все TLS-ключи, пароли и базы временные; контейнер
  и сервер удаляются после проверки. Нативный desktop GUI и браузерный GUI
  вручную не проверялись; UI проверен widget-тестами, gRPC-Web — wire-проверкой.
- `openspec validate add-message-technical-data --strict` и `git diff --check`
  — PASS. Проверен итоговый diff; рабочие FTN/SQLite-базы, конфигурация сервера,
  секреты и кеши не добавлялись. Коммита, релиза и архивации не выполнялось.

## Персональные фильтры эх — 2026-11-02

Изменение `add-personal-message-filters`: плановые проверки включают контракт,
SQLite CAS/migration, matcher, представление без RecordView, клиентский редактор,
навигацию/поиск и изолированные native TLS/gRPC-Web проверки.

Промежуточный замер `GrpcTest.PersonalFiltersKeepPaginationAtMaximumRuleCount`:
JAM с 120 письмами, 200 правил, страница 20 писем — 21 ms на локальном стенде.
Проверены total=120, offset=20, has_more, точный порядок ID, anchor последней
страницы и чередование свернутых/обычных строк без отметок чтения. Это наблюдение
одного запуска, не обещание производительности для любых FTN-баз.

Итоговые проверки реализации:

- Flutter 3.47.7 из `apps/frontend/`: `flutter pub get` — PASS,
  `flutter analyze --no-pub` — без замечаний; полный `flutter test --no-pub` —
  **614 PASS, 2 SKIP** (прежние browser-only сценарии). После последней точечной
  правки сохранения поискового контекста при изменении правил повторены фильтры,
  API и поиск — **69/69 PASS**. Отдельно проверены дедлайны всех новых RPC;
  тестовые зависшие обработчики освобождаются между запросами.
- UI/repository: общий и локальный scope, предзаполнение ровно одного условия,
  CRUD/enable, явное сохранение/отмена, потерянный ответ с прежним operation ID,
  конфликт CAS и обновление при несохранённом черновике, две копии repository,
  endpoint/epoch, unsigned uint64 revision, malformed ответы, late reveal.
  Проверены остановка Next на свернутом письме, следующая эха, цепочка, поиск и
  повтор после свернутого результата, явный reveal с диапазонами, удаление правила
  без автоматического чтения, скрытие тела/preview, отключение ответа и сохранность
  контекста; 390/1280 px, обе темы, масштаб текста 1.5.
- Корневые CMake configure/build — PASS. Полный CTest после исправления
  compatibility metadata — **419 сценариев: 414 PASS, 5 SKIP, 0 FAIL**.
  HPT-пропуски прежние: RealHptPackExportsNetmailAndEchoButNeverLocal,
  HptRoundTripAndConcurrentExportWithSharedWrapper, HptRoutingFixtures,
  PointMailboxCycle, PointMailboxCycleMapped. Они требуют внешнего HPT и не
  считаются PASS. После исправления проверки unknown enum по реальному protobuf
  wire повторён набор PersonalFilters/ReleaseSchemaCompatibility — **11/11 PASS**.
- SQLite-тесты: миграции прежних схем, атомарность/rollback при SQL/cancellation,
  повтор операции, параллельный CAS, рестарт и изоляция, UINT64_MAX без потери
  старшего бита и отказ при исчерпании revision, повреждённый JSON. Release metadata
  теперь указывает state_schema_max=11; fixture v9 удаляет все добавленные таблицы
  перед проверкой миграции. `build/update-venv/bin/python -m unittest discover
  -s scripts/release -p 'test_*.py'` — **96 PASS**.
- C++ scoped format-check — PASS. clang-tidy проверил 52 translation units;
  исправленный test_grpc.cpp повторно прошёл отдельно. Проверка неизвестного
  enum использует protobuf wire, не нативный out-of-range cast. Новых предупреждений
  нет; сообщения сторонних заголовков скрыты прежними фильтрами. Прежний nodiscard
  в test_process.cpp:244 не относится к изменению.
- `tools/proto/generate.sh --check`, strict validation
  `openspec validate add-personal-message-filters --strict` и `git diff --check`
  — PASS. Старые номера полей/default false и legacy чтение/поиск сохранены.
- `PATH=/Users/yurik/development/flutter-3.47.7/bin:$PATH python3
  scripts/check_personal_message_filters.py` — **PASS** на изолированных JAM,
  SQLite и TLS: два настоящих ApiClient одного профиля и другой профиль, CAS,
  повтор с потерянным подтверждением, общие/локальные правила, CP866/UTF-8 и
  KOI8-R override, collapsed search, UTF-16 после emoji, явный reveal, исключение
  Netmail и запрет чужого ящика. Envoy gRPC-Web выдаёт byte-exact представление
  и тот же набор правил. После перезапуска backend правила/revision и персональная
  прочитанность сохраняются. JAM byte-for-byte неизменен; полный SQLite iterdump
  до «Показать» не меняется, после раскрытия появляются обычные read/history effects.
  Использован существующий Docker image envoyproxy/envoy:v1.29.0 и штатный generator
  gateway config; сервер, контейнер, временные пароли/ключи/базы удалены по завершении.
- Ручная проверка desktop/browser GUI не выполнялась; интерфейс проверен widget
  тестами, native API — настоящим Dart-клиентом, gRPC-Web — TLS wire-проверкой.
  Push/автономная очередь не входят в первую версию; другой клиент получает
  актуальные правила при загрузке/возврате/обновлении. Старые клиенты не применяют
  сворачивание, поскольку оно не является ограничением доступа.

Итоговый diff проверен: прежние незакоммиченные изменения сохранены, рабочие базы,
локальный config.json, секреты, кеши и новые runtime-зависимости не добавлены.
Реализация не коммитилась, не публиковалась и пока не архивирована.


## Ограниченный lifecycle JAM и крупные письма, 03.11.2026

Изменение `fix-jam-resource-lifecycle-and-catalog` проверяет обе причины сбоя
amster2 на искусственных JAM, без рабочего конфига, баз, очередей и публикаций.
Использованы существующие CMake/Husky-зависимости и Flutter 3.47.7 / Dart 3.13.5.
Flutter из общего PATH оказался старее требуемого SDK; проверки повторены
закреплённой установленной версией, зависимости проекта не обновлялись.

Покрытие регрессий:

- 1000 областей при soft RLIMIT_NOFILE=1024: Build, все страницы TLS RPC,
  последовательный архивный поиск и настоящий HPT/административный цикл,
  включая повтор входящего пакета без дублирования доставки.
- Физические алиасы и второй каталог не снимают чужую byte lock; проверены
  timeout, отмена, независимость баз, бюджет 64 комплектов и частичный open
  с EMFILE. Измеренный пик удерживаемых JAM-fd — 192; после операций они закрыты.
- Независимо изменённые wire-длины тел 1 МиБ, 1 МиБ + 1 байт, 7 150 806 байт,
  10 МиБ и 10 МиБ + 1 байт: метаданные и статистика сохраняются, полное чтение
  сверх 10 МиБ даёт RESOURCE_EXHAUSTED без изменения прочитанности. Отправка
  свыше прежнего лимита 1 МиБ отклоняется.
- TLS gRPC передаёт ровно 10 МиБ ASCII и тело KOI8-R, расширяющееся до 30 МиБ
  UTF-8. CP866 проверена 16 параллельными чтениями 10-МиБ тел с повторением.
  Отмена в период активной lease освобождает файлы. MCP читает прежними малыми
  блоками; поиск/UUE не обходят бюджет и не подменяют отказ пустым результатом.
- Повреждённая область сохраняется со statistics_known=false: точные счётчики
  соседних областей, закладка, права, порядок и пагинация сохранены. Клиентский
  кеш сохраняет неизвестную статистику; карточка не показывает выдуманный ноль.
- На Linux нагрузка выявила ошибку сохранения errno: увеличение строки между
  iconv и проверкой E2BIG могло приводить к ложному corruption. После сохранения
  errno сразу после iconv стресс 16 крупных чтений прошёл три повтора.

### Замеры без sanitizer на macOS

Команды измерения: `/usr/bin/time -l build/backend/apps/backend/fidoback_tests
--gtest_filter=...`; искусственные данные создаются самим тестом.

| Сценарий | Наблюдение |
|---|---|
| ThousandAreaCatalogAndArchiveSearchHaveBoundedDescriptors | каталог 265 мс, поиск по 1000 областям 583 мс; между страницами +1 fd корневого каталога, открытых JAM-fd нет |
| ActiveFileBudgetFailsWithoutLeakingAndRecovers | 64 активные lease удерживают 192 JAM-fd; 65-я получает ресурсный отказ; после освобождения повтор успешен |
| LargeExistingBodySurvivesUtf8ExpansionAndTransport | max RSS 313 671 680 байт, около 299 МиБ |
| SixteenConcurrentLargeReadsReleaseTheirLeases, два прохода | max RSS 3 028 041 728 байт, около 2,82 ГиБ; после каждого прохода JAM-fd закрыты |
| CancellationDuringLargeReadReleasesTheFileLease, два прохода | max RSS 220 987 392 байт, около 211 МиБ; повторное получение lease успешно |

RSS включает сервер и TLS-клиенты **одного тестового процесса**, protobuf,
исходные/декодированные строки и транспортные буферы. Это не замер только
серверного процесса и не гарантия вместимости конкретного VPS. Крупные тела
не добавлены в новые кеши. Действует существующий лимит одновременных RPC
(по умолчанию 16); увеличение размера чтения не увеличивает параллелизм.
Проверки ограничивают входное тело 10 МиБ и сериализованный ответ 32 МиБ до
дальнейшей обработки; нехватка системных файловых ресурсов имеет отдельную
ошибку. Произвольный дефицит физической RAM этими тестами не моделировался.

### Проверки и воспроизведение

Корневые configure/build и полный CTest на macOS: 465/465. Linux Clang 19 в
локальном контейнере без сети: полный набор из 465 проверок успешен, проверка
прав пропущена под root и отдельно успешно выполнена от UID 65534.
Настоящий HPT задан через FFIDO_TEST_HPT в обоих окружениях; mock не используется
как доказательство полного почтового цикла. ASan/UBSan: 465/465; TSan — полный
набор с отдельным повтором тяжёлой проверки после достижения deadline под
совмещённой нагрузкой, без подавления гонок или изменения assertions/deadline.

Для sanitizer использованы существующие instrumented-prefix и CMake presets
из build/asan-ubsan-dependencies/prefix и build/mac-tsan-prefix. Установочный
MCP-тест в этих сборках требует DYLD_LIBRARY_PATH соответствующего prefix/lib:
санитайзерная staging-установка сама не содержит dependency dylib. Обычная
сборка проходит McpInstall без этого окружения. Локальный TSan preset указывал
на отсутствующий OpenSSL 3.6.5; только в build cache выбран уже установленный
OpenSSL 3.5.9. Файлы проекта, версии зависимостей и установочные проверки
ради успешного запуска не изменялись.

Flutter: pub get, analyze --no-pub и 617 тестов успешно (два прежних optional
пропуска); отдельно проверен 32-МиБ порог до protobuf-десериализации.
Web release build и Wasm dry run прошли. C++/Dart format checks и clang-tidy
затронутого backend пройдены; Python-файлы синтаксически проверены и покрыты
CTest. При сборке остаётся прежнее предупреждение ignored nodiscard в
неизменённом tests/integration/test_process.cpp:244; оно не введено изменением.
Ручной UI-просмотр 30-МиБ текста на физическом устройстве не выполнялся.

Production amster2 не обновлялся, nofile и журналы экспорта не менялись,
ack-export/ремонт JAM/перезапуск сервисов не выполнялись. Состояние рабочей ноды
не следует считать исправленным до отдельного согласованного развёртывания.

## MCP: отдельный бюджет каталога — 2026-11-04

Для `fix-mcp-catalog-deadline` каталог `ffido_list_areas` получает общий абсолютный
бюджет 30 секунд; остальные инструменты сохраняют пять секунд. На amster2 обход
514 разрешённых областей отдельными RPC занимал 13,069 с, один RPC — до 1,054 с.

Регрессионный stdio/TLS-тест с задержкой шесть секунд сначала воспроизвёл `GRPC_4`
на коде 1.0.20 (5,20 с), затем прошёл с исправлением. Наблюдения backend проверяют
один абсолютный deadline для авторизации и двух запросов областей, уменьшение
остатка после задержки и прежний пятисекундный бюджет обычного инструмента.
Дополнительно проверены отмена каталога, освобождение слота и EOF без ожидания
30 секунд. Все 17 MCP-проверок прошли.

Локально: корневые CMake Debug configure/build и 468/468 CTest с настоящим HPT
(`/Users/yurik/ftn/usr/bin/hpt`, 106,58 с); Flutter 3.47.7 — pub get, analyze без
замечаний, 617 тестов (два существующих optional skip); release-tools — 96 тестов.
clang-format, git diff --check и clang-tidy обеих изменённых единиц компиляции
прошли; диагностик проекта clang-tidy не выдал. CI и приёмка нового релиза на
amster2 выполняются следующим этапом перед завершением выпуска.

Первый полный PR CI для runtime-коммита `3392170` завершился успешно:
https://github.com/hashev/ffido/actions/runs/41785582285 . Проверены все восемь
платформенных пакетов, контейнер и Android QA API 24/25/35. После синхронизации
и архивирования OpenSpec обязательная CI повторяется на окончательном HEAD PR;
runtime-исходники и тесты при архивировании не менялись.

## 2026-11-04: быстрый каталог и избранное

Изменение `speed-up-favorite-echo-workflow`. Проверки локальные, без публикации PR/релиза и без обращения к рабочей ноде.

Синтетический TLS gRPC-сервер: 514 областей, по 40 существующих сообщений в каждой, отдельный профиль B, размеры избранного 0/5/50. Фикстура `LargeCatalogGrpcTest.CatalogPerformanceFixture` создаёт и удаляет собственные временные базы. Сравниваются прежний алгоритм клиента (26 страниц по 20 с полной статистикой) и новый опциональный режим. Запросы без новых параметров сохраняют прежнее поведение и служат контрольным путём.

«Холодный» означает первый запрос данного сценария без клиентского кеша, «тёплый» — повтор; файловый кеш ОС не сбрасывался. Это отдельные локальные замеры, не медиана нагрузочного теста и не прогноз сетевой задержки amster2. Значения измеряют серверные фазы сценариев; время рендеринга и WAN не включено.

| Сценарий | Прежний путь, мс | Новый путь, мс | RPC до → после | JAM для статистики до → после | Заголовки статистики до → после |
|---|---:|---:|---:|---:|---:|
| Первый показ общего каталога | 384.46 | 8.36 | 26 → 1 | 514 → 0 | 41120 → 0 |
| Повторный показ | 386.63 | 8.27 | 26 → 1 | 514 → 0 | 41120 → 0 |
| Поиск с 514 совпадениями | 393.04 | 8.42 | 26 → 1 | 514 → 0 | 41120 → 0 |
| После добавления закладки | 390.38 | 0.65 | 26 → 1 | 514 → 0 | 41120 → 0 |
| Актуализация после чтения одной избранной эхи | 388.81 | 0.79 | 26 → 1 | 514 → 1 | 41120 → 80 |

Для старого добавления показана только стоимость последующего перечитывания каталога (без самой мутации); для нового — подтверждённый AddBookmark без перечитывания. При возврате сравнивается актуализация списков после уже завершённого чтения. Общий лёгкий список после возврата вообще не запрашивается; если затронута загруженная избранная строка, выполняется только GetConference этой строки.

| Избранных областей | Первая страница холодная / тёплая, мс | Подготовка снимка для навигации, мс | Полный первый межэховый переход, мс |
|---:|---:|---:|---:|
| 0 | 4.44 / 4.51 | 4.37 | переход отсутствует |
| 5 | 7.30 / 7.12 | 4.47 | 7.68 |
| 50 | 14.87 / 14.42 | 5.77 | 8.45 |

Первый показ избранного: один RPC, JAM-статистика только min(N, 20) областей; для 50 избранных — 20 открытий вместо обхода всех 50. Снимок навигации — один RPC на этой фикстуре с limit=100 и ноль открытий JAM. Полный переход измеряется после исчерпания текущей эхи: снимок, проверка следующей, первая страница и чтение первого непрочитанного (4 RPC; 1 JAM для статистики и 2 для сообщений). Повторное обновление одной строки заняло 0.70 мс.

Длительности и число RPC измерены тестом. Счётчики работы со статистикой выведены из проверенного пути на фикстуре без удалённых сообщений: одно открытие на область и два прохода заголовков (GetMessageNumbers + GetHeader), то есть 80 заголовков на область. Это не системная трассировка файловых операций; чтения заголовков для листания/тела в эти счётчики не включены. Независимые регрессии с отсутствующими JAM-файлами подтверждают отсутствие обращений к JAM в лёгком каталоге и мутации; база за границей страницы закладок не читается.

UI-приёмка: ноль запросов общего каталога при холодном входе в избранное, подтверждении/повторе мутации, возврате из чтения и обычном переключении вкладок. Проверены сохранение поиска/прокрутки, отложенные ответы и ошибки, смена сессии, частичная пагинация с retry, точечное обновление счётчика с retry без повторного чтения тела, отзыв доступа и keyboard bookmark action. Старые проверки ожидания полного каталога и приоритета непрочитанных заменены проверками согласованной постраничной модели; ошибки, ACL и персональные фильтры сохранены.

Снимки `apps/frontend/build/catalog-appearance/`: общий список/избранное, 320 и 1280 px, светлая и тёмная темы; настоящие шрифты закреплённого Flutter загружены тестом. Проверены большие счётчики, неизвестность, длинные названия, F1/Escape; снимки просмотрены. Сгенерированные PNG в Git не добавляются.

Проверки:

- Корневой CMake Debug configure/build, 475/475 CTest с `FFIDO_TEST_HPT=/Users/yurik/ftn/usr/bin/hpt`, 112,27 с. После дополнения измерителя отдельно повторно собрана и проверена его фикстура.
- Flutter 3.47.7: pub get, analyze без замечаний, окончательный полный набор 628 успешных тестов и два прежних необязательных пропуска, включая повтор мутации без перечитывания каталога и удаление отозванной области из обоих сохранённых списков.
- Release-tools: 99/99; updater: 64/64. Новая матрица ровно из шести пакетов, отсутствие Intel-заданий, отказ при потере любого пакета, чтение исторических Intel-метаданных и отсутствие подстановки ARM для Intel проверены.
- Dart/C++ format и генерация proto проверены; clang-tidy изменённых четырёх translation units без диагностик проекта (штатные сторонние/NOLINT/filter предупреждения подавлены существующей конфигурацией).
- Удалённый GitHub Actions CI и платформенные сборки Windows/Linux/Android/macOS release в этой сессии не запускались. Их исход не выдаётся за успешный; локальная проверка workflow и release inventory не заменяет будущий PR CI. Публикация и обновление amster2 не выполнялись.

## Адаптивная компоновка клиента

План приёмки `adaptive-client-layouts`: размеры ниже заданы в логических пикселях,
не в физических пикселях снимка. Compact — до 600, medium — от 600 до 1024,
expanded — от 1024. Ограничения контента: списки 1120, чтение 960, формы 800.

Матрица: 320×568, 360×800, 412×915, 800×360, 600×960, 800×1280,
1280×800, 1024×768, 1440×900; границы 599/600 и 1023/1024 в обе стороны.
Все размеры проверяются при масштабе 1.0; compact, короткая высота и границы
дополнительно при 1.5/2.0, обе темы. Интерактивные области не менее 48×48,
без Flutter overflow, наложения соседних действий или горизонтального выхода
панели; поля и кнопки достижимы прокруткой при клавиатуре.

Действия письма: ответ в текущую область, пересылка, личный ответ, ответ в другую
область, цепочка. Иконка и подпись составляют цельную плитку; варианты «С цитатой» /
«Без цитаты» открываются внутри той же плитки, обычное нажатие сохраняет цитату.
Нижние переходы закреплены независимо от прокрутки письма. PNG с настоящими
шрифтами сохраняются в `apps/frontend/build/adaptive-appearance/` (не в Git).
Аппаратная приёмка должна указывать Android phone/tablet или AVD, Desktop,
размеры/плотность, клавиатуру, касание/мышь/Tab/Enter и ограничения проверки.
Результаты реализации добавляются ниже после выполнения соответствующих проверок.

### Результаты адаптивных панелей и форм (2026-11-04)

- `adaptive_layout_test.dart`: границы 599/600, 1023/1024, ограничения ширины и
  число колонок с TextScaler 1.0/2.0; проверки пройдены.
- `message_actions_test.dart`: 320 dp, два столбца при обычном тексте и один при
  200%, цельность вариантов цитирования, геометрия областей и вызовы; пройдено.
- `adaptive_screens_test.dart`: 22 сочетания размеров/масштаба читателя плюс поиск
  над клавиатурой; без переполнения, смена ширины не добавляет RPC. Учтён возврат
  в AppBar. Просмотрены PNG телефона 320, планшета 800 и Desktop 1440 в обеих темах.
- `adaptive_forms_test.dart`: формы подключения, выбор назначения, пересылки и
  кросспостинга, предпросмотр шаблона, технический диалог, ошибки профиля/каталога
  и пустое избранное. Проверяются 320×568, 800×360, 800×1280, 1440×900 с масштабами
  1.0/2.0 и клавиатурой; снимки настроек/назначения просмотрены для разных классов.
- Верхняя компактная панель оставляет поиск и создание письма, фильтры/обновление
  доступны в подписанном меню. При крупном тексте нижние переходы перестраиваются
  вертикально, чтобы слова не разрывались. Их обработчики и сочетания сохранены;
  80 существующих проверок навигации и команд прошли.
- Изменение размеров каталога сохраняет загруженные страницы, поиск, прокрутку и
  незавершённую операцию закладки. Черновик сохраняет адресата, текст, выделение и
  вложение; повтор неопределённой отправки использует прежний запрос и operation_id.

Android-приёмка использует только FakeTransport внутри интеграционного сценария,
без подключения к рабочему серверу и записи FTN. Запуск:

```sh
cd apps/frontend
flutter test --no-pub integration_test/reader_acceptance_test.dart -d emulator-5554 \
  --dart-define=FFIDO_ADAPTIVE_ONLY=true
```

Пройден Android 15/API 35 ARM64 AVD `ffido_footer_api35`: телефон 1080×2400,
плотность 2.625 (примерно 411×914 dp), тёмная тема; планшет 1600×2560,
плотность 2.0 (800×1280 dp), светлая тема, системный font_scale=2.0.
В обоих случаях выполнен реальный поворот portrait→landscape→portrait,
сохранён текст черновика, выполнена ровно одна синтетическая отправка.
Разрешение, плотность и масштаб AVD после проверки возвращены к исходным.
Физические Android-устройства не использовались.

Desktop/macOS: интеграционный сценарий выполнен в отдельном `adaptive-qa` через
`flutter run --no-pub -d macos -t integration_test/reader_acceptance_test.dart
--dart-define=FFIDO_ADAPTIVE_ONLY=true
--dart-entrypoint-args=--profile=adaptive-qa`. Сценарий сообщил `All tests passed`;
изменение тестовой поверхности 600×700→1200×800 сохранило черновик, отправка одна.
Обычный `flutter test -d macos` без именованного профиля упирался в занятый основной
профиль; рабочий экземпляр для проверки не закрывался и его данные не использовались.
При `flutter run` интеграционный результат проверялся по выводу самого сценария;
предупреждение об отсутствии host integration_test reporter относится к этому
способу запуска, а не считается отдельным пройденным тестом.

Ручная Desktop-приёмка выполнена через отдельный обычный QA-launcher в ignored
`apps/frontend/build/adaptive_ui.dart`, профиль `adaptive-ui`, FakeTransport:
мышью открыты список, письмо и ответ; окно реально изменено с 800×600 до примерно
500×450 логических пикселей и обратно. Текст `QA resize check` и адресат сохранились.
Проверены F1 и закрытие справки через Tab/Enter. В дереве доступности проверены
названия «Вид ответа», «Вид личного ответа», «Вид ответа в другую область».
Тестовые приложения после приёмки завершены. Отправка реальных писем не выполнялась.

Дополнительные стрессовые проверки форм используют длинные ошибки с URL/путями;
кнопки повтора доступны прокруткой даже при 800×360 и 200% текста. Полный набор
Flutter-тестов прошёл (666 успешных, 2 существующих необязательных пропуска);
после уточнения semantics вариантов ответа заключительный прогон также прошёл: 666 успешных, 2 прежних пропуска.
`flutter pub get` выполнен без изменения версий зависимостей. Физические Android,
нативные Windows/Linux и экранные дикторы VoiceOver/TalkBack отдельно не проверялись;
проверки semantics, клавиатуры и целевой платформы выполняются в widget-тестах.

Дополнительный нативный Android-прогон с
`--dart-define=FFIDO_ADAPTIVE_KEYBOARD=true` подтвердил настоящую IME:
`ADAPTIVE_KEYBOARD bottom=883.0` физических пикселя на телефоне. При открытой
клавиатуре пройдены поворот, сохранность черновика и единственная тестовая отправка.
Настройка AVD `show_ime_with_hard_keyboard` возвращена к исходному значению.

После добавления внешней прокрутки технического диалога адаптирован тест глубокого
списка: он выбирает Scrollable внутри ListView, проверяет смещение более 100000
и менее 30 построенных SelectableText для 8192 подполей. Четыре варианта (390/1280,
светлая/тёмная тема, масштаб 1.5) прошли; прогон занял 5 мин 22 сек. Проверка
не подменяется прокруткой внешней оболочки диалога.

Итог: `flutter analyze --no-pub` — без замечаний; форматирование Dart,
`git diff --check`, `openspec validate adaptive-client-layouts --strict` — успешно.
Backend-проверки не запускались: сервер и контракты не менялись. Изменение
не коммитилось, не публиковалось и не архивировалось в рамках apply.

## Счётчики личных и локальных областей в избранном (2026-11-05)

Избранное использует серверный unreadCount для читаемых NetmailArea и LocalArea,
включая personal.mail и персональные ящики. Положительное число выделяется как у эх,
известный ноль показывается явно, неизвестная статистика обозначается «—» с доступным
названием. Неподдерживаемый формат сохраняет прежнее объяснение и запрет открытия.
Общий каталог при showStatistics=false не показывает ни числа, ни прочерка.
Расширение не добавляет индикаторы областям без права чтения и Bad/Dupe/Robots.

`conference_card_test.dart`: 21 проверка прошла, включая состояния обоих новых типов
и отрицательные сценарии. Семантика серверной прочитанности, ACL и протокол не меняются.
Дальнейшие результаты интеграции экрана и общих проверок записываются после выполнения.

Смешанное избранное: 16 сочетаний нового API/legacy fallback, ширины 320/1280,
светлой/тёмной темы и масштаба 1.0/2.0 прошли. Проверены обычная NetmailArea,
персональный ящик, LocalArea personal.mail, локальная область с другим именем,
неизвестная статистика и эха; действие удаления закладки не перечитывает список.
Новый API запрашивается с bookmarked_only=true и omit_statistics=false.
PNG `favorite-private-*` сохранены в ignored `apps/frontend/build/adaptive-appearance/`;
визуально просмотрены узкий/широкий экраны, ноль, прочерк и положительные числа.

`catalog_return_test.dart`: 21 проверка прошла, включая 15 сценариев обычного Netmail,
персонального ящика и personal.mail. Чтение даёт видимый 0, отметка непрочитанности — 1;
ошибка точечного обновления допускает повтор, поздний ответ не восстанавливает данные
прежней сессии, отказ доступа удаляет строку. Контролируются RPC: обновляется только
затронутая область, полный список повторно не загружается (смена сессии ожидаемо
загружает список нового пользователя). Production-путь уведомлений не менялся.

Итоговые проверки: `flutter pub get` выполнен; `flutter analyze --no-pub` — без
замечаний; `flutter test --no-pub` — 712 успешных, 2 существующих необязательных
пропуска. Форматирование изменённых Dart-файлов, `git diff --check` и строгая
валидация OpenSpec пройдены. В коде приложения изменено только условие отображения
в ConferenceCard; механизм получения/актуализации статистики, сервер, protobuf,
зависимости, ACL и правила навигации не менялись. Проверки выполнялись локально
на FakeTransport и Flutter widget tests; живые ответы amster2, установка клиента
на реальные устройства и развёртывание в рамках этого apply не проверялись.

## Hardening: recovery, 5 ноября 2026

`JamWriter::Recover` больше не разыменовывает отсутствующий physical owner для сохранившегося ID области с форматом Squish/MSG. Незавершённая операция сохраняется в карантине; отказ SQLite распространяется и оставляет pending. Шесть постоянных регрессий сохраняют настоящий journal, переоткрывают metadata и проверяют неизменность трёх JAM-файлов для Squish/MSG/удалённой области и отказа записи карантина.

Debug build и `ctest --test-dir build/backend -R 'MissingRecoveryOwner|JamRecoveryTest|JamLock|JamAccess' --output-on-failure --parallel 4`: 40/40. CLI LLDB использован как fallback после ранее подтверждённых таймаутов MCP; результат отдельного запуска записан в локальный `/tmp/ffido-apply-recovery-lldb.log`. Рабочие базы не использовались.

### Hardening: client session lifecycle

В `ApiClient` подтверждённый Login проверяет актуальность после retirement и перед возвратом; clear/logout/dispose инвалидируют прежний вход. Серверный отзыв выполняется отдельным каналом и не отменяет новый вход. `SessionManager` использует общий для клиента порядок storage writes и версию намерения; поздний read/write не отменяет выход.

Новые регрессии используют completers, разные manager и настоящий локальный gRPC для retirement. `flutter analyze --no-pub` с Flutter 3.47.7 — без замечаний. API/session + Settings/profile/startup tests: 68/68. Dart MCP `run_tests` отказал из-за SDK 3.11.4 против ^3.13.0, поэтому использован закреплённый CLI. `list_running_apps` вернул пустой список: hot restart/runtime не выполнены.

### Hardening: backend, измерения и ресурсы

Синтетические fixture используют только временные JAM/SQLite и loopback gRPC.
Команды: `ctest --test-dir build/backend -R 'CatalogStatisticsAndRegistryPerformanceFixture|UueChunkPerformanceFixture|ExclusiveProbeUnderSustainedReaders' -V`.
Каждый C++ CTest ограничен watchdog 300 с; process helper отдельно ограничивает
ожидание завершения дочернего MCP десятью секундами (как чтение ответа);
отдельные output-failure tests требуют завершения за три секунды.

Для каталога сохранено по 20 samples каждого размера. Локальные raw logs:
`/tmp/ffido-apply-stats-before.log`, `/tmp/ffido-apply-stats-after.log`.
Числа ниже — миллисекунды p50/p95, Debug Darwin arm64, не production SLA.

| Workload | До | После |
| --- | ---: | ---: |
| Registry Build, 100 областей | 5.161 / 5.521 | 5.347 / 5.760 |
| Registry Build, 1000 областей | 68.657 / 70.136 | 61.913 / 63.524 |
| Registry Build, 5000 пустых областей | 599.276 / 611.924 | 334.875 / 361.637 |
| Statistics, 1 область × 10000 сообщений | 90.763 / 93.987 | 25.843 / 26.583 |
| Statistics, 100 областей × 100 сообщений, page 20 | 21.059 / 21.505 | 8.619 / 9.075 |
| Statistics, 1000 областей × 100 сообщений, page 20 | 29.792 / 30.107 | 18.202 / 18.674 |

Read status теперь считается по точным live message numbers, user и generation
пакетами по 100. Вычисленное по исходникам число read-status SQL statements:
10000→100 для hot area, 2000→20 для page20×100. Это не trace измерение всех SQL.
Тест проверяет 201 live ID, устаревший ID, другого пользователя/generation,
несортированный/повторный ввод и отмену; service regression помечает удалённое
письмо прочитанным и проверяет точный unread. Реестр physical owners чистится
один раз до Build, а не при каждом элементе. Alias/coordination tests сохранены.

Независимые archive cursor имеют собственные mutex и shared lifetime; глобальный
registry больше не удерживается при JAM IO. Все активные/удалённые из registry,
но ещё используемые scans учитываются atomic reservation в прежних пределах
32 МиБ/cursor и 128 МиБ суммарно. Параллельный continuation того же cursor
возвращает controlled resource error, не потребляя одну страницу дважды.
`Archive|Mcp`: 36/36 focused tests прошли до общей приёмки.

MCP regressions проверяют server-side cancellation до освобождения stdout,
целые JSON после возобновления чтения, ping, EPIPE, flood и EOF с pending output.
Prepare двух draft одновременно достигает test backend; lost reply/restart и
concurrent same-draft send используют прежний durable operation ID.
Отмена UUE waiter при заблокированном owner раньше не освобождала waiter до
release (baseline `/tmp/ffido-apply-wait-before.log`), после изменения освобождает.
Общий helper не переустанавливает absolute deadline и проверяет отмену после
захвата mutex. Focused UUE/Crosspost/MCP: 69/69 на этом этапе.

UUE payload стал shared immutable: Chunk копирует только возвращаемый slice,
а повторная ACL/fingerprint/source проверка сохранена. Суммарные копии payload
при полном чтении F: прежние K×F snapshots плюс slices → F slices; это вывод из
кода, не allocator counter. Weak live-payload accounting не позволяет TTL/prune
выдать quota уже удерживаемого reader байтам. Отдельная regression удерживает
reader на JAM lease, переводит fake clock через TTL, проверяет отказ quota и
повторное принятие после release. Восемь focused UUE tests прошли.

UUE benchmark: F=4096 и 1048576 (default maximum), chunks 16384/65536, Q=1/4/16,
искусственные sources (для 1 МиБ — 45 частей), deadline каждого Chunk 5 с.
Raw logs `/tmp/ffido-apply-uue-before.log` и `/tmp/ffido-apply-uue-after.log`
содержат samples, completed/error codes и process high-water RSS (на Darwin байты).
До/после наблюдались около 72.8/56 МиБ peak RSS; фоновые сборки различались,
поэтому это не контролируемое доказательство изменения latency. Перевал за
5-секундный deadline при Q16 вызывает deadline и последующие cache misses;
он записан как отказ, а не успешная обработка. Cached quotas и output queue
не эквивалентны RSS: Assemble decoder, protobuf, JSON и allocator имеют отдельный
lifetime. Полный in-flight admission эксперимент ещё не завершён.

EX-probe на временном coordination inode при четырёх непрерывных SH readers:
один запуск 20 probes дал p50 183 мс, p95 201 мс, 10 timeout из 20 при бюджете
200 мс. Это подтверждает риск starvation на искусственной нагрузке, а не
поведение настоящего HPT. Протокол flock и порядок source/target не изменены.

### Hardening: sanitizer install и диагностическая среда

Instrumented ffido-mcp получает INSTALL_RPATH к соответствующим instrumented
gRPC/protobuf; это локальная sanitizer stage, не переносимый release package.
Debug и ASan `McpInstall` focused прошли; startup probe требует exit 2 и Usage,
а loader failure остаётся ошибкой с returncode и ограниченным stderr.
Два новых Python negative/positive tests прошли; release suite 101 tests,
update suite 64 tests прошли на этапе до финальной приёмки.

Host Dart MCP остаётся на Dart 3.11.4 и отказал в focused run_tests. Plugin host
должен быть перезапущен с Flutter SDK `/Users/yurik/development/flutter-3.47.7`
первым в PATH (Dart 3.13.5), затем заново добавить root `apps/frontend`, проверить
версии и выполнить analyze_files/run_tests. Repo SDK constraints не ослаблены;
в проектной `.codex/config.toml` нет настройки этого plugin-owned сервера.
CLI fallback выполняется из `apps/frontend`: `flutter pub get --enforce-lockfile`,
`flutter analyze --no-pub`, `flutter test --no-pub` с указанным SDK.
LLDB MCP ранее давал timeout; recovery проверен CLI LLDB на тестовом процессе.

Android `adb devices` не показал подключённых устройств; recreation/detach,
сохранение UUE и installer callback на устройстве не проверены. Native lifecycle
задача пересекается с `add-managed-updates`; её checklist не изменялся.
У macOS seenMessages живёт вместе с watcher, Android pending callbacks требуют
отдельной проверки lifecycle; эти риски не объявлены устранёнными.

### Hardening: footer snapshots и окончательное закрытие редактора

Standalone Dart probe с закреплённым SDK выполнил 20×10000 операций: до правки
map удерживал 10000 завершённых snapshot entries до смены epoch. После явного
`forgetCompleted` на окончательном успешном закрытии редактора остаётся ровно
одна deliberately uncertain операция. Epoch удаляет и её. Raw samples:
`/tmp/ffido-apply-footer-memory.log`, `/tmp/ffido-apply-footer-memory-after.log`.
Probe использовал dart:mirrors только для наблюдения приватной map, не менял
production API ради счётчика. Standalone preferences возвращают null footer;
живой Flutter snapshot/uncertain retry проверен отдельной регрессией с изменением
настроек и 10000 завершений. RSS процесса включает JIT/allocator и не равен
retained bytes map; отдельный steady-state heap dump не снимался.

Cleanup вызывается редактором непосредственно перед успешным Navigator.pop,
после всех awaits и проверки mounted/epoch. Repository сам не очищает snapshot
после ответа RPC: известный успешный ответ тоже можно повторить с тем же ID.
Частичная UUE/crosspost операция и ошибки сохраняют snapshot. Focused footer,
message/UUE repositories: 24/24; analyze без замечаний; полный Flutter test после
этого изменения: 724 успешных, 2 существующих необязательных пропуска.

### Hardening: CancelMonitor baseline

`CancelMonitorTest.OfferedConcurrencyThreadCpuAndCancellationFixture` предлагает
1/16/64 вызова с 64 server slots; по 20 samples, окно CPU 100 мс после 100 мс
settle, временная JAM lease удерживается до отмены. Raw samples:
`/tmp/ffido-apply-monitor-tests.log`. Whole-process CPU median: 0.320/5.002/12.894
мс за 100 мс; median thread count под нагрузкой: 19/64/178. Это сумма gRPC,
клиентских async threads и CancelMonitor, не изолированный CPU monitor.
Client-cancel p95: 0.158/0.304/6.370 мс. При Q64 395 из 1280 запросов были
RESOURCE_EXHAUSTED; быстрые отказы не включены в latency успешной отмены.
В этом fixture не доказывается одновременное admission всех предложенных RPC
или время освобождения server slot по client status. Строгая server-side отмена
проверяется отдельными UUE/Crosspost/MCP barriers до release owner.

CancelMonitor оставлен: baseline показывает расходы всего процесса и насыщение,
но не доказывает выгоду конкретной замены poll thread без изменения deadline и
shutdown semantics. Replacement/shared scheduler не вводился спекулятивно.

### Hardening: контрольные эксперименты

Для проверки причин R1/R4 временно собраны два локальных baseline: прежний
`server.cpp` из HEAD и удержание общего archive registry во время IO с try-lock,
как до изменения. Регрессии на baseline отказали ожидаемо: backend не получил
cancellation при заполненном stdout; независимый cursor получил 20/20 resource
errors. После эксперимента исходники и обычные binaries восстановлены, те же
сценарии прошли: archive 0/20 отказов, p50/p95 independent call около 0.39/0.55 мс.
Raw `/tmp/ffido-apply-control-before.log`, `/tmp/ffido-apply-control-after.log`;
baseline archive моделирует прежнюю гранулярность lock, сохраняя новую memory
reservation, и не является полной сборкой старого commit.

20 чередующихся пар UUE fixture (1 МиБ, 45 sources, chunk 64 КиБ, Q1) выполнены
на той же машине без sanitizer. Baseline копирует полный immutable payload под
cache mutex при каждом Chunk, воспроизводя прежнюю K×F стоимость; остальной
код одинаков. p50: 601.141→606.500 мс; p95: 680.635→662.415 мс; 0 ошибок в обоих
наборах. Peak RSS median 51.57/51.68 МБ (десятичные байты): данный опыт не
доказывает улучшение peak RSS, который включает подготовку multipart.
Критерий отсутствия ухудшения p95 более 10% на выбранном paired fixture выполнен;
устранение K полных payload copies подтверждается различием единственного
участка кода. Raw `/tmp/ffido-apply-uue-paired-copy-baseline.log` и
`/tmp/ffido-apply-uue-paired-optimized.log`. Временные variants не включены в diff.

В дополнение к первоначальным focused tests прошли: cancel Upload другой операции
того же user, вычисленный второй user того же из 64 stripes, независимый bucket,
Crosspost waiter до release owner, duplicate active request ID, три send одного
draft, archive call одновременно с заблокированным Prepare. RequestLock tests
проверяют already-cancelled/expired budget и неизменяемый absolute deadline.

TSan полный повтор выявил слишком короткий новый общий process-watchdog:
`TenMiBExistingBodyStillUsesSmallArchiveBlocks` получил правильный ответ, но
`Finish` с прежним новым пределом 3 с не дождался exit. В самом `main.cpp`
предусмотрено до 5 с на `GrpcRuntime::Shutdown` после Serve. Общий helper приведён
к 10 с, как watchdog чтения ответа; exit code по-прежнему проверяется. Отдельные
EPIPE/flood/EOF output-failure tests сохраняют явно заданные 3 с, а cancel barrier
остаётся 1 с до release owner. Это не изменение RPC deadline или writer drain
(250 мс); окончательный TSan gate после правки ещё требуется.

### Hardening: SQLite bulk и контрольные RPC

Постоянные fixtures: `SQLiteStoreTest.BulkReadContentionSeparatesExternalBusyAndMetadataWait`
и `BulkMetadataGrpcTest.BulkTransactionAndExternalWriterControlRpcLatencyFixture`.
По 20 samples без внешнего writer и с внешней транзакцией, удерживаемой 50 мс;
10000 live read-status rows, один atomic receipt, два пользователя, параллельные
ValidateToken/bookmark/small read и настоящие loopback TLS RPC RestoreSession,
AddBookmark, GetConference. `sqlite3_trace_v2` ставится только тестовым helper на
создаваемое временное соединение и снимает SQL count/PROFILE BEGIN. Trace не
печатает SQL bindings или токены. Pre-SQL time — ожидание C++ mutex плюс подготовка
statement, отдельно от PROFILE времени SQLite BEGIN; это не сумма взаимоисключающих
интервалов (другие threads ожидают C++ mutex одновременно с busy owner).

| Workload (мс p50/p95) | До | После |
| --- | ---: | ---: |
| Bulk 10000, без внешнего writer | 22.456 / 23.090 | 20.698 / 21.459 |
| Bulk 10000, внешний writer | 105.151 / 113.584 | 105.850 / 112.768 |
| RestoreSession RPC p95, без writer | 23.855 | 21.554 |
| AddBookmark RPC p95, без writer | 23.849 | 21.546 |
| GetConference RPC p95, без writer | 23.948 | 21.686 |
| GetConference RPC p95, внешний writer | 96.102 | 96.709 |

Сохранено 10004 SQL statements на bulk: оптимизация не притворяется уменьшением
их числа. Число привязок user/conference/generation сокращено 30000→3; reset
сохраняет эти bindings, изменяется только message_id. BEGIN/COMMIT, receipt и
проверка отмены каждой строки сохранены. Throughput без внешнего writer примерно
445→483 тыс. отметок/с по median, без отказов. Внешний writer остаётся главным
источником задержки: PROFILE BEGIN p50/p95 baseline 74.5/80 мс из-за backoff
SQLite busy handler, хотя блокирующая внешняя транзакция держится 50 мс.
Auth выполняется до slots по исходникам Dispatch, поэтому admission не ограничивает
её ожидание metadata mutex. Пул соединений и partial bulk commits не вводились.

Raw: `/tmp/ffido-apply-bulk-before.log`, `...bulk-after.log`,
`...bulk-rpc-before.log`, `...bulk-rpc-after.log`. Baseline RPC измерен отдельной
временной сборкой прежнего участка sqlite_store.cpp; затем исходник и бинарник
восстановлены. Bulk/rollback/SQL failure/receipt/two-user и RequestLock tests:
12/12 на этом этапе.

### Hardening: output queue memory probe

20 отдельных MCP процессов с искусственным token и неиспользуемым loopback
endpoint выполняли initialize, 28 tools/list без чтения stdout, затем flood 100
запросов. Ни один RPC или публикация не выполнялись. Каждый процесс завершился
с exit 1 за менее трёх секунд; RSS до/во время pending output и время exit
сохранены в `/tmp/ffido-apply-output-memory.log`. Это наблюдение отдельного
workload; 4 МиБ/32 строки проверяются устройством writer и protocol regressions,
а не объявляются общим RSS лимитом. После exit ресурсы освобождает ОС.

### Hardening: fsync черновиков MCP

Test-only shared interposer (`tests/support/mcp_sync_fault.cpp`) инжектирует один
EIO на fsync временного файла только в явно выбранном синтетическом state_dir и
только для prepared/attempted/completed. Он загружается через environment только
дочернего тестового MCP, не устанавливается и не меняет production SaveSecret.
Prepare error не создаёт публикацию; attempted error не вызывает CreateMessage;
completed error оставляет повтор прежнего draft/operation ID без дублирования.
После ошибки удаляется временный файл, следующий fsync разрешён, повтор успешен.
Три concurrent send также возвращают одно сообщение. Focused MCP: 21/21.

### Последовательное повторное применение от v1.0.23, 5 ноября 2026

Рабочая база — stable 0ab3af60f0ae42f8ef92c0fa65e01de8a5999fcb, отдельный
worktree ffido-revalidate. Сначала применены только счётчики conference-browsing:
Flutter 3.47.7 pub get --enforce-lockfile, analyze, 712 tests (2 прежних optional
skips), check_dart.py --check — успешно. Debug build с publication-deps prefix
и OpenSSL 3, HPT check_ctest.py — 475/475 без skipped. check_cpp.py прошёл
111 файлов/57 translation units. Python update/release suites — 64/99.
Свежий CMake сначала выбрал системный OpenSSL 4 вместо OpenSSL 3 подготовленного
gRPC; конфигурация исправлена теми же explicit OPENSSL paths, что в исходном
Debug cache. Код ради окружения не менялся.

Затем перенесён зафиксированный hardening. Первая полная Debug/HPT проверка:
501/502; новый serialization probe завершался exit 1 после gRPC cleanup deadline.
Focused воспроизведение подтвердило дефект helper: Client оставался жив во время
GrpcRuntime::Shutdown. Scope приведён к production main.cpp; production Serve
не менялся. После исправления — 10 focused повторов подряд и полный HPT gate
502/502 без skips. ASan-первый прогон использовал прежний helper и требует
пересборки; его результат не объявляется успешным.

Свежий output probe: /tmp/ffido-sequential-output-probe.py, 20 процессов
Debug ffido-mcp, только synthetic token и loopback endpoint без RPC/публикаций;
raw: /tmp/ffido-sequential-output-memory.log. Initialize → 28 tools/list без
чтения stdout → flood 100 запросов. Каждый завершился exit 1 в пределах 3 с.
Максимальный наблюдавшийся RSS и p95 exit приведены ниже; это не общий предел
памяти процесса. На этом промежуточном этапе очередь включала текущую запись: 4 MiB/32 сообщения;
serialization mutex допускала один dump, до четырёх worker сохраняли результаты.
Ниже описана последующая регрессия ping → cancel и исправленная модель writer.
Regressions проверяют EPIPE/EOF/flood, целостность JSON и доставку cancel backend
при удерживаемом serializer до release, с внешними watchdog и cleanup.

Output probe: max RSS 23281664 байт; p95 flood exit 50.21 мс.

### Native lifecycle при повторном hardening

Android API 24 ARM64, отдельный одноразовый AVD `ffido-sequential-24`, только
`emulator-5588`: `test_android_flow.py --process-restart --native-lifecycle`
с Java 17.0.21+9 и release QA APK A/B прошёл все 11 сценариев. Артефакт:
`build/hardening-native/android-qa-final/result.json`. Синтетический QA сертификат,
не production manifest/certificate и не проверка Play Protect. Подключённый
личный телефон не использовался. После проверки эмулятор остановлен.

Подтверждён и исправлен повтор terminal callback при уничтожении Activity:
`recover` и поздний `installResult` могли оба вернуть cancelled. AndroidUpdater
теперь дедуплицирует уже переданный terminal result в текущем экземпляре;
новый install сбрасывает отметку, сохранённый результат остаётся доступен после
перезапуска процесса. В тесте Activity действительно DESTROYED, AMS always-finish
включён test-only Java helper и восстановлен cleanup. Проверены recovery ровно
одного результата, сохранность preferences/session, отказ от document picker
без ложного успеха, повторная отмена document picker, process restart и A→B.
Код сохранения документа не менялся: Back сначала закрывает клавиатуру, поэтому
harness ожидает закрытия DocumentsUI, а не принимает первый Back за cancellation.

macOS XCTest с настоящим filesystem watcher воспроизвёл накопление имён удалённых
IPC-файлов: 20 циклов до исправления давали 20 ошибок. После intersection
`seenMessages` с текущими файлами все 20 циклов и освобождение weak updater
прошли. Production macOS release build также успешен. Постоянный runner:
`python scripts/update/test_macos_lifecycle.py --frameworks
apps/frontend/build/macos/SourcePackages/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64`.
Runner компилирует production Swift и тот же RunnerTests XCTest во временный
каталог, не запускает пользовательский Flutter профиль. В CI добавлен этот gate;
Android smoke включает native-lifecycle и закреплённую Java 17.

Локально доступен Xcode 27.1 (27A9275), AppleClang 21; закреплённый в CI Xcode
26.3 отсутствует. Это проверка локальным SDK, а не заявление о прохождении
официальной матрицы Xcode 26.3. Linux/Windows native paths не менялись и здесь
не собирались. Результаты не заменяют production-device/Play Protect gate из
`add-managed-updates`: новый change и его задачи не создавались и не дублировались.

### Полная матрица каталога: 20 повторов до/после

Debug, AppleClang 21/Xcode 27.1, один Mac, одинаковые закреплённые publication-deps
и OpenSSL 3; без эмулятора и параллельной сборки. Baseline в отдельном
`build/hardening-baseline/source`: conference_service.cpp, sqlite_store.cpp и
jam_catalog.cpp от v1.0.23, с теми же test-only наблюдателями. Неиспользуемый
новый pure-virtual SQLite метод реализован в baseline адаптером через старый
IsMessageRead; baseline ConferenceService продолжает вызывать прежний путь.
Это контролируемое сравнение этих трёх компонентов, не полный checkout старого
backend с новыми ABI. TLS WorkScope включается только fixture, без изменения RPC.

Команда: `build/backend/apps/backend/fidoback_tests
--gtest_filter='Matrix/CatalogWorkloadTest.*'`. Семь параметров: 1/100/1000
областей × 100/10000 писем, отдельно Build на 5000 пустых областях. Каждый Build
создаёт свежий registry, каждый GetConferences возвращает страницу максимум 20
областей с точными counters. Первое чтение и 19 повторов сохранены по отдельности;
«cold» означает новый application registry, OS page cache не сбрасывается.
Raw до/после: `build/hardening-validation/catalog-{before,after}.log`.
Все 7 fixtures прошли в обеих сборках; p50 — median, p95 — nearest-rank 19/20.

| Областей × писем | statistics p50/p95 до, мс | после, мс | SQL до → после |
|---|---:|---:|---:|
| 1 × 100 | 0.981 / 1.022 | 0.391 / 0.426 | 103 → 4 |
| 1 × 10000 | 93.113 / 95.919 | 25.653 / 26.550 | 10003 → 103 |
| 100 × 100 | 22.021 / 22.258 | 8.271 / 8.405 | 2140 → 160 |
| 100 × 10000 | 1947.694 / 1991.083 | 511.558 / 513.371 | 200140 → 2140 |
| 1000 × 100 | 31.153 / 31.541 | 18.137 / 18.359 | 3040 → 1060 |
| 1000 × 10000 | 1962.059 / 1978.012 | 521.161 / 522.417 | 201040 → 3040 |

JAM чтение намеренно не исчезло: для 20 × 10000 писем в обоих вариантах
600020 pread / 32020480 байт / 60 открытий companion files. Для 20 × 100 —
6020 / 340480 / 60. Raw сохраняет mutex_wait_ns и byte_lock_wait_ns для каждого
из 20 повторов; это ожидание конкретных lock, не физический disk I/O. Увеличение
числа областей не увеличивает JAM чтение beyond page, но metadata проверка
доступных областей по-прежнему зависит от их количества.

Build 5000: p50/p95 614.969/665.476 → 325.164/327.861 мс, 15000 успешных JAM
companion opens в обоих вариантах. Для 1000 × 10000: 70.880/75.212 →
58.356/59.697 мс. На одной области микроизмерение Build было 0.109/0.128 →
0.136/0.174 мс; это не улучшение данного малого workload. Оптимизация выбрана
по нагруженным registry и statistics, а не обещанию ускорения каждого вызова.

Q=1/16/64 измерены отдельно с общим исходным 5-секундным budget каждого запроса,
индивидуальными timings/status/work counters. На 100/1000 × 10000 при Q16/Q64
оба варианта исчерпали deadlines у всех запросов: ускорение serial statistics
не решает contention массовых точных counters. На 1 × 10000 при Q64 baseline
13/64 ошибок, после 0/64. Остальные случаи — без ошибок. Быстрые отказы не
засчитываются как throughput. Точные counters оставлены избранному; общий лёгкий
каталог использует существующий omit_statistics, без чтения JAM headers.

### UUE: копирование payload и границы рабочей памяти

Постоянный параметризованный benchmark:
`--gtest_filter='Matrix/UueWorkloadTest.UueChunkPerformanceFixture/*'`.
4 КиБ и 1 МиБ проверяют полную передачу с chunk 16384/65536, Q=1/4/16;
1 МиБ покрыт одиночным историческим source (body около 1.4 МиБ, в пределах
read limit 10 МиБ) и multipart Upload/Commit. Максимум в конфигурации fixture —
16 МиБ, part_body 256 КиБ, max_parts 1024, user/global quota 64/128 МиБ.
Для 16 МиБ создаются 89 обычных синтетических numbered legacy messages;
проверяется полный Assemble/SHA и Chunk начала/середины/конца/EOF, отдельно
каждая пара chunk/Q в шести cases. Это boundary microbenchmark, не полная
передача 16 МиБ. Одиночный source 16 МиБ не допустим существующим read limit;
этот предел не увеличивался. Max cases явно используют разрешённый 60-секундный
request budget, остальные — 5 секунд. Внешний watchdog каждого case — 300 секунд.

Изначальный max-fixture тратил время на Upload/Commit manifest serializer;
CLI LLDB собственного fixture показал повторный manifest.dump в Commit.
Это отдельная работа, поэтому генерация max historical sources исключает её
из Chunk benchmark. LLDB MCP не подключён; стек:
`/tmp/ffido-sequential-uue-max-stack.log`. Рабочие процессы не отлаживались.

Для причинного сравнения проведены 20 пар fresh processes, чередуя до/после:
`FFIDO_UUE_SINGLE_SAMPLE=1` и filter с suffix `/1` (multipart 1 МиБ,
chunk64 КиБ, Q1). В baseline только в Chunk возвращена копия всего immutable
payload под cache mutex; все проверки sources/deadlines/quota одинаковы.
Обе стороны передали все байты, проверили SHA/EOF, без ошибок запросов.
Baseline специально нарушает новый EXPECT payload_copy_bytes == returned bytes
и завершается exit1 ровно из-за этого утверждения; его нельзя выдавать за
прошедший regression suite. Все 20 optimized процессов завершились exit0.
Raw: `build/hardening-validation/uue-{before,after}-NN.log`.

| Метрика на полную передачу 1 МиБ | До p50/p95 | После p50/p95 |
|---|---:|---:|
| elapsed, мс | 637.242 / 645.889 | 636.930 / 649.713 |
| payload copied bytes | 18874368 / 18874368 | 1048576 / 1048576 |
| cache mutex hold, нс | 422416 / 564293 | 110688 / 157250 |
| retained RSS после, байт | 51757056 / 53805056 | 51838976 / 52002816 |
| process peak RSS, байт | 51789824 / 53837824 | 51871744 / 52035584 |

JAM bytes 25925884, hash bytes 24795367, companion opens 2295 на передачу
одинаковы: повторная проверка источников и прав не удалена. Throughput median
около 1.57 МиБ/с в обеих версиях; p95 не ухудшился более 10%. Подтверждён выигрыш
в копировании (18→1 МиБ) и удержании cache mutex, а не существенное ускорение
всей операции. RSS отражает также allocator и исходные сообщения, поэтому
сокращение copied bytes не приравнивается к такому же сокращению RSS.

Бюджеты разделены:

- Cached payload остаётся в user/global quotas, включая живые shared payload
  после eviction. Chunk копирует только возвращаемый slice, максимум 64 КиБ;
  повторная проверка одного historical body ограничена 10 МиБ. Число RPC
  ограничено существующим server admission, это отдельный ресурс.
- Assemble до чтения/parse/decode резервирует консервативный logical charge:
  `8*max_file_bytes + 12*10MiB + 12*64KiB*max_parts`. Это учитывает capacities
  decoder/streams, временные перекодировки source и bounded metadata. In-flight
  cap — global_quota_bytes плюс один такой max charge, поэтому хотя бы одна
  допустимая максимальная сборка помещается. Конкурирующие операции могут
  получить RESOURCE_EXHAUSTED, без усечения или изменения max_file/part limits.
  RAII освобождает reservation при успехе, ошибке, исключении и cancel.
- Writer принимает JSON, один поток сериализует/пишет. До 32 сообщений;
  logical 4 МиБ включает консервативную оценку retained JSON и двойной размер
  serialized line, включая текущую запись. Ответ не более 512 КиБ; больший
  заменяется явным RESOURCE_EXHAUSTED. Удержание active call продолжается до
  enqueue, поэтому результатов вне очереди не больше четырёх.
- Эти admission charges не являются общим RSS cap. Allocator high-water,
  protobuf, входной JSON, source-validation и process/runtime учитываются
  отдельно; RSS не обязан немедленно падать после освобождения объектов.

`UueWorkingReservationsReleaseAfterSuccessErrorCancellationAndEof` удерживает
реальную сборку барьером после reservation: проверяет quota rejection другого
пользователя, release/retry после успеха/невалидного block/cancel, Chunk EOF и
invalid offset. `InterruptedJamReadPreservesCancellationWithoutHidingActiveIoErrors`
фиксирует ещё одну найденную причину INTERNAL: остановленный JAM Read возвращал
общий ReadError. Теперь inactive RequestScope даёт CANCELLED/DEADLINE, а active
I/O error и corruption остаются INTERNAL. Regression получен на настоящем
временном JAM read, не подменой возвращаемого gRPC status.

Writer regression дополнен ping перед cancel при занятом serializer: старый
код задерживал reader на сериализации ping и не доставлял cancel. До правки
focused test упал; после переноса сериализации в writer MCP suite 23/23.
Near-limit escaped body дополнительно проверяет успешный ответ 384–512 КиБ,
а превышение даёт явную ошибку и не ломает следующий запрос.

### Текущая среда диагностики и проверки FE

Для revalidation root Codegraph сообщил отсутствие индекса; новый индекс не
создавался. Dart MCP получил root `ffido-revalidate/apps/frontend`; focused
analyze_files conference_card завершился без ошибок, running apps отсутствуют.
MCP run_tests использовал host Dart 3.11.4 и отказал по ^3.13.0, поэтому это не
успешная MCP test-проверка. CLI fallback: явный
`/Users/yurik/development/flutter-3.47.7/bin/flutter` (Dart 3.13.5), pub get
--enforce-lockfile, analyze без замечаний и полный test — 724 passed, два прежних
optional skips. `scripts/check_dart.py --check` — 197 файлов; pinned protoc36.2
`tools/proto/generate.sh --check` — без diff. Generated и lock-файлы не менялись.
LLDB MCP не подключён; применён CLI LLDB к своему UUE fixture, без attach к
рабочим процессам. Hot reload/runtime/device MCP не выполнялись: приложения
в соответствующей DTD-сессии не было.

Python suites финально повторены Python 3.12.16 в отдельном build/update-venv,
с точными release requirements: update 64/64, release 101/101. Более ранние
результаты Python 3.15 выше — промежуточные, не замена закреплённой версии.
`actionlint .github/workflows/build.yml`, strict validation hardening change и
conference-browsing spec прошли. Production Android APK после QA снова собран
штатным `flutter build apk --release` с pub resolution и Java17; тестовый driver
не является production target. Последний macOS lifecycle runner также выполнен
Python3.12: XCTest 1/1, внутри 20 create/remove циклов.

Повтор output probe после переноса dump в writer: 20/20 управляемых exit1,
max наблюдавшийся pending RSS 23511040 байт, p95 flood exit 75.22 мс.
Raw: `/tmp/ffido-sequential-final-output-memory.log`. Это process workload,
не гарантия RSS для произвольного инструмента.

Полный Debug/HPT gate после этих правок: 519/519 без skips. Raw UUE
из текущего CTest сохранён в `build/hardening-validation/uue-final-debug.json`.
При 16 МиБ Assemble читает 23293920 JAM bytes, хеширует 63046384 bytes,
267 companion opens; payload/SHA совпадают. Результаты boundary Chunk:

| chunk | Q | completed/errors | elapsed, мс | copied bytes | RSS после, байт |
|---|---:|---:|---:|---:|---:|
| 16384 | 1 | 1/0 | 3542.0 | 49152 | 191315968 |
| 16384 | 4 | 4/0 | 13700.1 | 196608 | 143458304 |
| 65536 | 1 | 1/0 | 3529.7 | 196608 | 193134592 |
| 65536 | 4 | 4/0 | 12925.5 | 786432 | 188776448 |
| 16384 | 16 | 16/0 | 50041.0 | 786432 | 107790336 |
| 65536 | 16 | 16/0 | 37826.7 | 3145728 | 101220352 |

Остальные workload и индивидуальные error codes сохранены в raw вместе с
cache_hold_ns, hash/JAM bytes, peak RSS. Эти max timings получены внутри
полного CTest parallel2, а не используются как quiet speed comparison.

В полном Debug workload 1 МиБ/chunk16 КиБ/Q16 оба source-варианта получили
16/16 controlled errors при 5-секундном budget (состав уточнён ниже); chunk64 КиБ/Q16
завершились 16/16. Это не выдаётся за успешную передачу всех режимов: suite
проверяет отсутствие INTERNAL, отсутствие порчи и контролируемый deadline,
а serial Q1 обязан завершиться. Результат показывает стоимость неизменённой
source revalidation; её удаление ради benchmark в этот change не включалось.

Внешний process sampler (`build/hardening-validation/process-samples.jsonl`)
дополнительно наблюдал RSS и число потоков через ps раз в секунду. Для optimized
каталога наблюдались до 65 потоков (64 callers и главный) — service не создаёт
дополнительный thread на область. Sampler запущен посреди baseline, поэтому его
RSS/threads baseline не используются как симметричное speed/memory сравнение;
симметричные UUE RSS наблюдения приведены в таблице 20 пар выше.

После промежуточных 519/519 Debug и 519/519 ASan/UBSan обнаружена ещё одна
причина 404 в concurrent UUE workload: первый deadline source validation удалял
общий cached payload, оставшиеся читатели теряли валидный attachment. Прежде
зафиксированные 16/16 ошибки состоят из 1 DEADLINE и 15 NOT_FOUND, а не 16
независимых deadlines. Проверка не скрыта, raw сохранён. Новая постоянная
`UueValidationDeadlinePreservesPayloadForRetry` удерживает настоящий JAM owner,
даёт Chunk исчерпать deadline внутри source validation (проверен mutex wait),
освобождает owner и повторяет чтение. До правки retry падал, после — пять
повторов подряд вместе с reservation regression проходят. CANCELLED/DEADLINE
теперь сохраняют payload, следующий запрос заново проверяет sources/ACL;
revocation, changed source и остальные ошибки по-прежнему инвалидируют cache.
Промежуточный TSan на прежнем бинарнике остановлен после этой правки; его
нельзя объявлять финальным успехом. Все три набора повторяются на 520 cases.

Дополнительная проверка Android 35 нашла дефект нового harness, а не updater:
современный installer полупрозрачен, нижняя FlutterActivity остаётся PAUSED и
видимой, поэтому always-finish не уничтожает её. Доказано dumpsys. Harness
открывает полноэкранные Settings, ожидает фактический DESTROYED, возвращается
к installer и отменяет установку; это действительно recreation, без замены
assert на «Activity отсутствует/неважно». Document picker допускает оба системных
package names `.documentsui`; cleanup обрабатывает AOSP/Google installer.
После правки Android35 прошёл 12/12 сценариев, Android25 — 11/11, с Python3.12
и теми же disposable release A/B. Raw/results:
`build/hardening-native/android-qa-35-fixed/result.json`,
`build/hardening-native/android-qa-25/result.json`. Эмуляторы изолированы,
always-finish восстановлен false, APK подписаны только QA ключом.

Финальный повтор обновлённого harness на Android24 также прошёл 11/11:
`build/hardening-native/android-qa-24-recheck/result.json`. Итого реальные
изолированные installer/native lifecycle сценарии проверены на API24/25/35
ARM64; это не Linux x86_64 CI emulator builds. Все три одноразовых эмулятора
после работы остановлены. Личный Android и рабочий backend не затрагивались.

После последней UUE правки Debug/HPT gate повторён полностью: 520/520 без skipped,
310.60 с, CTEST_PARALLEL_LEVEL=2. Формат clang-format19.1.7 и check_cpp.py:
116 файлов / 59 translation units, успешно. Локальный clang-tidy23.1.4 использует
текущий Apple SDK; это не Linux clang19 CI. Новые diagnostics не подавлялись.
Логи: `/tmp/ffido-sequential-verified-debug-{build,test}.log`,
`/tmp/ffido-sequential-verified-cpp.log`. Python3.12 после изменения Android harness
повторён: update64/release101 успешно, actionlint и strict OpenSpec validation
также прошли. Исправление прерывания UUE не меняет normal Q1 copy benchmark:
новая ветка срабатывает только при source CANCELLED/DEADLINE.

Финальный ASan/UBSan 520-case прогон выявил ошибку изоляции CancelMonitor
benchmark: 519 passed, один sample Q64 дал 64 RESOURCE_EXHAUSTED и 0 CANCELLED.
Memory/UB diagnostics не было. Между burst тест ожидал лишь клиентские futures;
это не гарантирует возврат backend handlers и освобождение slots. Следующий
burst мог целиком встретить предыдущие активные handlers. EXPECT_GT(cancelled,0)
сохранён, результат не превращён в skip или «допустимый любой status».
Test-only gRPC proxy теперь считает вход/выход настоящего backend ListMessages;
каждый sample ждёт всех входов и всех возвратов до освобождения удерживаемого
JAM owner и следующего burst, с watchdog 1 секунда. Production CancelMonitor не
менялся, diagnostic API не добавлялся. Debug focused: пять повторов по 60 samples
(1/16/64 × 20), успешно. Полные наборы после исправления helper повторяются;
предыдущий ASan прогон не объявляется успешным.

CancelMonitor после server-completion barrier: пять focused повторов в каждом
из Debug, ASan/UBSan и TSan прошли (примерно 67/68/83 с на пять повторов).
Ни assertion, ни timeout не ослаблены, production монитор не заменялся.
Последний полный Debug/HPT после этой правки: 520/520 без skipped, 210.55 с.
Весь format-check повторён clang-format19.1.7; изменившийся test_grpc.cpp
дополнительно проверен clang-tidy с текущей compilation database и Apple SDK.
Остальные 58 translation units уже прошли полный check_cpp на неизменённом коде.
Логи final acceptance имеют префикс `/tmp/ffido-sequential-accepted-`.

Последний полный ASan/UBSan/HPT после исправления benchmark: 520/520 без skips,
361.38 с, installed McpInstall и новый UUE retry regression прошли. Matching
instrumented dependency prefix сохранён; suppressions/ослабление diagnostics не
добавлялись. Предыдущий 519/520 failure остаётся описан выше как исходный дефект
helper, не как успешный sanitizer результат. Raw финального набора:
`/tmp/ffido-sequential-accepted-asan-test.log` и `build/backend-asan/ctest-release.xml`.

Два optional Flutter E2E, ранее пропущенные только из-за отсутствия env, отдельно
выполнены на финальном Debug backend и закреплённом HPT: 2/2, без skips (4 с).
Команда из apps/frontend с Flutter3.47.7:
`FFIDO_E2E_BACKEND=/absolute/path/build/backend/apps/backend/fidoback
FFIDO_TEST_HPT=/absolute/path/pinned/hpt flutter test
test/api/private_areas_e2e_test.dart test/api/point_mailboxes_e2e_test.dart`.
Для cert helper выбран OpenSSL3 в PATH. Проверены реальный TLS transport,
изоляция owner/двух points, durable mail/restart и HPT export/import; bulk mark
100000 сообщений около 510 мс. Все базы/сертификаты только временные. Итого
покрыты 724 обычных FE теста и оба optional E2E; полный набор не выдаётся за
один запуск 726 tests, это два проверенных запуска. Raw:
`/tmp/ffido-sequential-accepted-flutter-e2e.log`.

Последний полный TSan/HPT: 520/520, без skips и ThreadSanitizer warnings,
838.85 с. Оба Q16 max16MiB cases завершились за 153.19/168.18 с внутри внешнего
300-секундного watchdog, остальные cases также прошли. Установленный MCP,
serialization/ping/cancel, fsync fault, UUE retry и archive tests не исключались.
Логи: `/tmp/ffido-sequential-accepted-tsan-test.log`,
`build/backend-tsan/ctest-release.xml`. Debug/ASan/TSan полные raw test logs
сохранены в `build/hardening-validation/accepted-{debug,asan,tsan}-full-test.log`
перед focused повторами, чтобы LastTest.log последующего CTest не затёр данные.

После полных наборов восемь выбранных recovery/MCP/UUE/concurrency cases
повторены `ctest --repeat until-fail:5` в Debug, ASan/UBSan и TSan: 8/8 в каждом
окружении, каждый case прошёл все пять раз (120 исполнений всего). Проверены
stale pending/quarantine/journal-unavailable, EX-probe при SH readers, UUE
reservation/retry после deadline, durable concurrent send и ping-before-cancel
при занятом serializer. Логи: `/tmp/ffido-sequential-accepted-{debug,asan,tsan}-repeat.log`.
CancelMonitor дополнительно имеет собственные пять повторов в каждом окружении.

Итог повторного применения: conference-browsing отдельно проверен на stable
v1.0.23, затем hardening доведён до всех задач. Последние BE/HPT наборы:
Debug 520/520, ASan/UBSan 520/520, TSan 520/520, ни одного skipped. FE724 +
2 реальных E2E, Python64/101, Android24/25/35 native lifecycle, macOS release и
watcher lifecycle проверены. Непроверенные конфигурации: официальный Xcode26.3
(локально только27.1), Linux/Windows desktop builds и Linux x86_64 Android CI;
production certificate/Play Protect acceptance не выполнялся. Это не выпуск
релиза. Коммит, публикация и развёртывание на amster2 не выполнялись.

### Release 1.0.24: Android35 CI follow-up

Первый PR44 CI (42046956619, bb816df) прошёл все jobs, кроме native lifecycle
Android35 x86_64. Packaged launch успешен, но после recreation тест сразу после
tap Cancel делал am start FFIDO, не дождавшись OS callback. В артефакте новый
Dart engine восстановил `pending`, cancelled не появился; лог показывает принудительное
перемещение installer task в фон. Это не подтверждённая системная отмена, и
принимать её за выполненную нельзя.

Harness теперь повторяет нажатие только доступной системной кнопки Cancel
при сохранённом pending/preparing и ждёт `cancelled`, записанный настоящим
receiver в синтетические installer preferences. Только затем выводит FFIDO
вперёд и сохраняет прежний assert ровно одного Dart cancelled результата.
Unexpected terminal outcome и timeout остаются ошибками; skip/новых разрешённых
status нет. Эти preferences читаются только на явно выбранном rootable QA
эмуляторе, не содержат пользовательских credentials и не переписываются тестом.
В CI-артефакты добавлены window.xml и activity-state.log для следующей диагностики.

На Android35 ARM64 с размером 320×640/density160 полный новый сценарий прошёл
12/12 на свежих release QA A/B текущего исходника. Result:
`build/hardening-native/pr44-cancel-ack-small35-final/result.json`. Emulator settings
восстановлены, одноразовый emulator остановлен. Python3.12 update64/release101,
actionlint и diff-check прошли. Production Kotlin/Dart/C++ этим follow-up не менялись;
официальная CI-матрица повторяется на следующем SHA.

### PR #44: повторная проверка Docker cache

Две попытки контейнерной проверки на `0a308c0` выполнили все 520 HPT-тестов,
но новый daemon повторно скомпилировал приложение и выполнил тесты, затем
достиг лимита 600 секунд при упаковке. Точная причина выбора слоёв общего
GHA scope не установлена. Для проверки экспорта добавлен отдельный scope
с run ID и attempt; общий кеш и лимит 600 секунд сохранены. Проверка
в новом daemon и smoke готового образа остаются обязательными.

## Входящий CHRS в JAM на amster2, 10 ноября 2026

`git apply --check` и пересборка HPT прошли на закреплённой ревизии
`c2a91d64cee0e6cd357376d30c9285ee3f9c624f`. `verify-amster2.py` воспроизвёл
несогласованные байты и CHRS на старом worker и прошёл на исправленном с
официальным FFIDO 1.0.25. Проверены по два письма обычной и UTF-8 эхи,
MSGID/REPLY, исходящий CP866, транзит, неоднозначный CHRS, другой intab и
отключённая политика. На принимающей стороне без override и манифеста
чтение, технические данные и поиск по теме и телу подтвердили KOI8-R.
`verify-netmail.py` прошёл четыре сценария pack/toss с отдельными JAM.

Кандидат объединяет прежний набор и одну подтверждённую поправку для
`ru.photo` №454. Штатный `ffido-jam-encoding-check --dry-run` на снимке и
на актуальных JAM с доступом только для чтения подтвердил 301 798 записей
в 326 базах, без отклонённых строк.

На снимке просмотрено 799 367 записей в 566 настроенных физических JAM-эхах,
включая 107 с override. Сравнение признаков псевдографики и кириллицы дало
187 приоритетных записей для ручной проверки после предыдущего аудита.
Признаки сами по себе не подтверждают кодировку. Кандидат содержит только
№454 из новых записей.

На отдельной копии смена ссылки на манифест и обратное переключение меняли
эффективный декодер №454 между CP866 и KOI8-R. №453 и новое тестовое письмо
оставались читаемыми. При активном кандидате все три письма найдены по теме
и телу через `FindMessage`. SHA-256 шести файлов тестовой JAM совпали до и
после переключений. С прежним worker изолированный тест снова воспроизвёл
дефект, а повторный прогон с исправленным прошёл. Поиск по всей копии
`ru.photo` через `SearchArchiveMessages` отдельно вернул ошибку чтения JAM
`kCorruptedData`. Целевой поиск по проверяемым письмам прошёл.

## Исторический CHRS +7 FIDO, 10 ноября 2026

Целевой набор CTest для JAM, манифеста и архивного поиска прошёл 13 проверок.
Linux-кандидат из исходников 1.0.25 с правкой CHRS прочитал все 20 подтверждённых
исторических записей `ru.photo`, №453 и №454. Через gRPC проверены имена, тема,
тело, исходная метка и фактический декодер. Архивный поиск по всей эхе прошёл
четыре страницы по теме и нашёл №454 по телу. Искусственное письмо с реальными
байтами CP866 и `+7_FIDO` читалось и находилось как CP866. SHA-256 шести
файлов изолированной JAM совпали.

Read-only аудит просмотрел 799 374 записи в 566 JAM-эхах. 3 647 записей с
исторической меткой вне `ru.photo` выделены для ручной проверки. Новый
dry-run на актуальных данных подтвердил 301 818 из 301 818 поправок в 326
базах. Предыдущая пара прошла контрольный dry-run на 301 797 поправках.
Рабочий config, активный манифест и контейнеры сверены до и после проверок.
Полный backend gate с закреплённым HPT `c2a91d64cee0e6cd357376d30c9285ee3f9c624f`
завершился успешно: 509 проверок, без пропусков.


## Hardening: повторная приёмка 15 ноября 2026

Проверки выполняются на текущем незакоммиченном дереве; прежние отчёты выше
не выдаются за результаты этого прогона. Debug: штатный `./build.sh build`.
Python из существующего `build/update-venv/bin/python`: `-m unittest discover
-s scripts/update -p 'test_*.py' -v` — 64/64; аналогичный release suite —
101/101. Логи: `/tmp/ffido-hardening-python-{update,release}-20261115.log`.
`openspec validate harden-code-quality-and-concurrency --strict` прошёл.
В рамках hardening исполняемые Android/Swift интеграции не изменены; их
непроверенные lifecycle-сценарии остаются отдельной задачей 6.4.

### Задача 4.6: короткие ответы и границы памяти MCP

Добавлен `McpGrpcTest.SmallPingAndErrorFloodsRespectPendingMessageBudget`: после
заполнения pipe ответами tools/list отдельные процессы получают 128 коротких
ping либо unknown-method без чтения stdout. Ожидается exit 1 в пределах
watchdog 3 с; helper завершает дочерний процесс при провале assertion.
Целевая команда:

```sh
ctest --test-dir build/backend --output-on-failure -V -R 'SmallPingAndErrorFloods|ClosedOutputAndPending|OutputFloodTerminates|CancellationReachesBackendWhileAnotherWorkerOwnsSerializer'
```

Все четыре сценария прошли. Вместе они проверяют закрытый stdout, EOF с
ожидающим выводом, flood, отмену при удерживаемом serializer и cleanup.
Лог: `/tmp/ffido-hardening-writer-20261115.log`.

Отдельные 20 MCP-процессов использовали искусственный token, endpoint
127.0.0.1:1, initialize, 24 tools/list без чтения и 128 чередующихся
ping/unknown. RPC и FTN-публикации не выполнялись. RSS измерен `ps -o rss=`
до нагрузки и после подачи tools/list; это снимки, не непрерывный peak probe.
RSS до нагрузки: 21 921 792–22 118 400 байт, медиана 22 020 096; при ожидающем
выводе: 22 052 864–22 249 472, медиана 22 151 168. Все процессы завершились
с exit 1: 54.16–159.98 мс после начала flood, медиана 94.49 мс. Raw JSONL:
`/tmp/ffido-hardening-output-memory-20261115.jsonl`.

Сверка `Output::Push/Run`: очередь ограничена 4 МиБ и 32 сообщениями;
счётчики включают строку, вынутую writer из deque до завершения write.
Сериализация выполняется одним владельцем. Эти пределы не включают исходный
protobuf, JSON/structuredContent и его текстовую копию, ожидающую сериализации
ответную модель worker, allocator и библиотеки gRPC. Наблюдаемый RSS поэтому
не называется лимитом 4 МиБ. Near-limit in-flight приёмка остаётся задачей 6.9.

### Задача 7.2: Debug и обязательный HPT gate

`./build.sh build` завершился успешно.
`FFIDO_TEST_HPT="$PWD/build/publication-deps/prefix/bin/hpt" python3 scripts/release/check_ctest.py build/backend`
прошёл 509/509, без skips, 446.61 с. Дополнительный новый writer-тест прошёл
после пересборки вместе с тремя связанными сценариями; уникальный охват —
510 зарегистрированных cases. HPT взят из существующего закреплённого
publication prefix. Лог: `/tmp/ffido-hardening-ctest-20261115.log`.
`python3 scripts/check_cpp.py --build-dir build/backend` прошёл: 117 файлов,
61 translation unit. Исправлены только два обнаруженных нарушения формата
в archive_search.cpp и test_jam_write.cpp; проверки не ослаблялись. Лог:
`/tmp/ffido-hardening-cpp-20261115.log`.

### Задача 7.3: sanitizer gate остаётся открытым

ASan/UBSan собран через штатный wrapper с
`SANITIZER_DEPENDENCIES_PREFIX="$PWD/build/asan-ubsan-dependencies/prefix"`.
Первый полный запуск без FFIDO_TEST_HPT прошёл с пятью HPT skips и не считается
интеграционной приёмкой. Повтор с
`FFIDO_TEST_HPT="$PWD/build/publication-deps/prefix/bin/hpt" CTEST_PARALLEL_LEVEL=4 python3 scripts/release/check_ctest.py build/backend-asan`
прошёл 509/509 без skips за 196.60 с, включая McpInstall. Лог:
`/tmp/ffido-hardening-asan-hpt-20261115.log`.

Старый `build/mac-tsan-prefix` ссылается на отсутствующий OpenSSL 3.6.5 и
не прошёл CMake generate (нет импортированных OpenSSL::SSL/Crypto). Сборка
TSan повторена с подготовленным `build/tsan-dependencies/prefix` и успешно
завершилась. Полный набор: один провал из 509, пять HPT skips. Провал —
`GrpcKoiLargeTest.CancellationDuringLargeReadReleasesTheFileLease`: после
клиентского CANCELLED не удаётся получить lease в течение 10 с. Отдельная
команда `ctest --test-dir build/backend-tsan --output-on-failure --repeat until-fail:3 -R '^GrpcKoiLargeTest.CancellationDuringLargeReadReleasesTheFileLease$'`
снова упала на первом повторе, 22.84 с. Это assertion failure, не отчёт TSan
о data race; утверждать первопричину по одному assertion нельзя. Логи:
`/tmp/ffido-hardening-tsan-20261115.log`,
`/tmp/ffido-hardening-tsan-cancel-20261115.log`.

LLDB MCP в текущем списке инструментов отсутствует. CLI `sample` своего
тестового процесса не завершился за 15 с; CLI LLDB дошёл до `run`, но
debugserver не вернул launch/стек за 75 с. Оба тестовых запуска остановлены;
посторонние процессы не затрагивались. Стек не получен, runtime-диагностика
через debugger не заявляется выполненной.

### Неполные измерения 5.1, 6.7 и 6.9

Повтор существующих fixtures:

```sh
ctest --test-dir build/backend --output-on-failure -V -R 'CatalogPerformanceFixture|CatalogStatisticsAndRegistryPerformanceFixture|UueChunkPerformanceFixture|UueCacheHasPerUserQuota|UueExpiredPayloadHeldByReaderStillCountsAgainstQuota'
```

5/5 прошли за 105.69 с; raw —
`/tmp/ffido-hardening-performance-20261115.log`. В этом проходе не было
параллельного CTest из другой конфигурации; фоновые native build/emulator и
clang-tidy ещё работали, поэтому это не изолированный performance baseline.

Каталог, 20 последовательных samples; p50 здесь — верхняя медиана, p95 —
nearest rank. 1×10000: 33.87/35.77 мс; 100×100: 11.85/12.34 мс;
1000×100: 24.73/26.42 мс. Для каждого workload все 16 и 64 конкурентных
service calls завершились успешно. Existing fixture ещё не даёт полный
требуемый набор SQL count, фактических JAM bytes/opens, mutex/lease wait и
отдельных cold/warm распределений; задача 5.1 не закрыта. Отсутствие этих
счётчиков — недостающая реализация измерительного fixture, а не ограничение MCP
или доказательство отсутствия затрат.

UUE: default config max_file_bytes=1048576, chunk_bytes=65536, part_body_bytes=32768,
max_parts=128, user_quota=8 МиБ, global_quota=64 МиБ. Для 4 КиБ — один source,
для 1 МиБ — 45 sources; chunks 16/64 КиБ, Q=1/4/16. Все потоки завершили полную
загрузку без ошибок. 1 МиБ / 64 КиБ: Q=1 — 664.19 мс, Q=4 — 2641.98 мс,
Q=16 — 10858.86 мс; aggregate throughput около 1.5 МиБ/с. High-water RSS процесса
на macOS достиг 55 803 904 байт; он включает подготовку multipart и не является
retained RSS после очистки. Не измерены фактические copied/hash/JAM bytes,
cache-mutex hold и retained RSS; нет 1-МиБ single-source варианта и расширенной
конфигурации верхнего допустимого размера 16 МиБ. Задача 6.7 не закрыта.

Quota и held-payload tests прошли, но Assemble по исходникам декодирует до
проверки помещения в cache. Данный прогон не выделяет память одновременно
собираемых near-limit файлов и не доказывает достаточность общего in-flight
бюджета для Assemble/Chunk плюс MCP JSON/protobuf. Для 6.9 ещё нужны отдельные
замеры cached/in-flight/queued и normal/error/cancel/EOF release в одной
ресурсной модели; показания ru_maxrss существующего fixture их не заменяют.
Внешнего блокера для добавления этих измерений не установлено; задачи остаются
неотмеченными, а не объявляются завершёнными по частичным данным.

### Задача 6.4: Android lifecycle — реальная попытка

Dart MCP первоначально видел только macOS/Chrome. Запущен отдельный
неработавший `ffido_footer_api35` AVD, serial emulator-5554. Для сборки найден
имеющийся JDK 17 в `build/hardening-java17/jdk-17.0.21+9/Contents/Home`,
использован закреплённый Flutter `/Users/yurik/development/flutter-3.47.7/bin/flutter`.
Штатный запуск:

```sh
build/update-venv/bin/python scripts/update/test_android_flow.py --flutter /Users/yurik/development/flutter-3.47.7/bin/flutter --sdk "$HOME/Library/Android/sdk" --serial emulator-5554 --directory "$PWD/build/hardening-android-20261115" --java-home "$PWD/build/hardening-java17/jdk-17.0.21+9/Contents/Home" --process-restart
```

Оба release APK A/B из текущего дерева собраны. На API 35 приложение A запустилось,
QA sentinel preferences/secureSession/footerPreferences были true. Первый click
Install B не состоялся за 90 с: UIAutomator показал системный диалог
`System UI isn't responding`, а не экран приложения/installer. Native callback,
Activity recreation, detach и сохранение файла этим прогоном не проверены.
Выполнен reboot только этого тестового эмулятора для повторной попытки.
Лог: `/tmp/ffido-hardening-android-20261115.log`; build-A.log/build-B.log и
flutter-stream.log — в `build/hardening-android-20261115/`. Ключи QA эфемерные,
production-ключи не использовались, build artifacts в Git не добавлялись.

На macOS по исходникам seenMessages живёт до deinit watcher и не очищается
вместе с удалением старых message-файлов в install. Это остаётся проверяемым
риском накопления, а не выполненным lifecycle-тестом и не подтверждением утечки
с измеренным retained RSS. Для закрытия 6.4 нужна работающая Android QA-сессия
и отдельная native macOS нагрузка watcher; общий update A→B не заменяет их.

### Задача 7.4: Python и согласованность

Update 64/64 и release 101/101 повторены на существующем окружении, строгая
валидация изменения и git diff --check прошли. Native release APK A/B собраны
штатным QA helper из текущих исходников; это build-проверка, не успешная
приёмка Android lifecycle. Исполняемые Kotlin/Swift интеграции в этом изменении
не правились. Непроверенные runtime-сценарии явно оставлены в 6.4, неполные
performance/resource критерии — в 5.1/6.7/6.9, TSan — в 7.3.

### Android API 35: повтор после устранения системного ANR

После reboot тот же отдельный эмулятор стал доступен. SHA-256 QA APK из
текущего дерева проверены `fixture_manifest/read_fixtures`; повтор выполнен
тем же helper с `--fixtures build/hardening-android-20261115 --process-restart`
в новом `build/hardening-android-retry-20261115`. Получен result.json: API 35,
release 41001→41002 через системный installer, permission denial, pending
confirmation/cancel, отмена после SIGKILL и восстановления процесса, отказы
foreign-key/foreign-id/downgrade, успешная замена пакета и сохранение
preferences/secureSession/footerPreferences. Play Protect не проверялся.
Лог — `/tmp/ffido-hardening-android-retry-20261115.log`.

У нового процесса A после восстановления две одинаковые строки
`recovered=cancelled/result=cancelled`: источниками могут быть startup recover
и installResult callback. Это наблюдение требует привязки к одной установке
и проверки дедупликации; число завершений прежнего MethodChannel.Result из этих
строк не следует. Поэтому результат обычного update QA не закрывает требование
6.4 о lifecycle/ровно одном результате, recreation/detach и сохранении файла.
После завершения остановлен только запущенный в этой работе emulator-5554;
посторонние устройства/службы не затронуты.

После добавления нового writer-теста ASan и TSan пересобраны без смены
инструментированных зависимостей. Focused writer: ASan 4/4, TSan 5/5 (в том
числе повтор прежнего cancellation failure), логи
`/tmp/ffido-hardening-{asan,tsan}-writer-20261115.log`. Дополнительно ASan
повторил по три раза пять recovery/MCP/RequestLock cases: все прошли,
`/tmp/ffido-hardening-asan-repeat-20261115.log`. Повтор полного TSan с HPT
выполняется последовательно, чтобы отделить межтестовую конкуренцию от
внутритестовой; первый провал не удалён из отчёта.

### Финальное усиление flood-regressions

`McpProcess::WaitForExit` позволяет ждать exit, оставляя stdin открытым.
Оба flood-теста теперь используют именно его: EOF больше не может ложно
подтвердить срабатывание output budget. Во всех трёх конфигурациях выполнена
пересборка и `ctest --test-dir build/<configuration> --output-on-failure
--repeat until-fail:3 -R 'SmallPingAndErrorFloods|OutputFloodTerminates'`: два
сценария × три повтора прошли в Debug, ASan и TSan. Логи:
`/tmp/ffido-hardening-final-{backend,backend-asan,backend-tsan}-writer-20261115.log`.
Изменённые C++ test/helper прошли `clang-format --dry-run -Werror`;
`git diff --check` прошёл. Повтор полного CTest после правки helper включён
в текущий последовательный TSan/HPT проход; production-логика writer не менялась.

### Итог последовательного TSan/HPT

`FFIDO_TEST_HPT="$PWD/build/publication-deps/prefix/bin/hpt" CTEST_PARALLEL_LEVEL=1 python3 scripts/release/check_ctest.py build/backend-tsan`
завершился успешно: 510/510 без skips, включая McpInstall и усиленные writer
regressions. Отдельно 9 recovery/MCP/RequestLock cases прошли по три повтора:
`/tmp/ffido-hardening-tsan-repeat-20261115.log`. Полный лог:
`/tmp/ffido-hardening-tsan-hpt-20261115.log`.

Задача 7.3 оставлена открытой: исходный parallel=4 запуск и отдельный повтор
дали assertion failure освобождения lease после cancel. Последовательный
успех доказывает проверку этой конфигурации, но не объясняет два прежних
провала. Увеличивать timeout, исключать тест либо скрывать результаты не стали;
для закрытия требуется локализовать зависимость от нагрузки и подтвердить
исходную параллельную конфигурацию. Это ограничение приёмки, не data-race report.

Итог checklist: закрыты 4.6, 7.2 и 7.4; 33/38. Открыты 5.1, 6.4, 6.7, 6.9,
7.3. Внешних блокеров для реализации недостающих benchmark-счётчиков 5.1/6.7/6.9
не обнаружено: это оставшаяся инженерная работа, а не объявленные недоступными
проверки. Код production writer и native интеграций не менялся; добавлены
регрессия/ожидание завершения в test helper и две точечные правки C++ формата.
Архивирование, коммит и публикация не выполнялись.

## Измерения hardening 5.1, 6.7 и 6.9 (2026-11-15)

Повторяемый runner: `python3 scripts/hardening_measurements.py all --output
build/hardening-measurements-complete-20261115`. Выходной каталог должен быть
новым. Для focused-повтора доступны `catalog`, `uue`, `resources`, `mcp`,
`registry` и `--case '<glob>'`; по умолчанию 20 повторов. `report.json`
сохраняет конфигурацию, compiler, source SHA-256, все численные наблюдения,
команды, outcomes и p50/p95; соседние `.log` сохраняют полный вывод CTest.
Runner не считает неполный набор наблюдений успешным. Его parser, матрица,
контроль полноты и сохранение неуспеха проверяются штатным `unittest`.

Каталог: 1×100, 1×10000, 100×100, 1000×100; Q=1/16/64; статистика включена
и `omit_statistics=true`; по 20 новых процессов с cold/warm проходами.
Cold означает пустые application caches, без сброса системного page cache.
Страница — 20 областей, сортировка по имени. Отдельно штатные fixtures
проверяют Build 5000 областей, Statistics и обход 1000 областей при неизменном
низком NOFILE. Счётчики показывают фактические executions подготовленных
SQLite statements (продолжение SQLITE_ROW не новый запрос), успешные
логические открытия JAM и прочитанные pread bytes. Wait timers измеряют
ожидание metadata/cache mutex, JAM mutex/file lock и coordination lease;
это сумма времени работников, а не слагаемые wall latency. Данные и ответы
проверяются на каждом успешном запросе. Для нагрузки отдельно сохранены все
ошибки, успешные latency и throughput: быстрый отказ не считается ускорением.

UUE: F=1 МиБ с одним/несколькими источниками и F=16 МиБ с несколькими;
Chunk=16/64 КиБ; Q=1/4/16; 20 раундов, последний — EOF. Одно тело для F=16 МиБ
не помещается в существующий JAM read limit 10 МиБ, поэтому такой заведомо
недопустимой комбинации нет. Искусственные входящие JAM-записи обходят только
ограничение размера исходящего письма; production read limits сохраняются.
Конфигурация Chunk: max_file_bytes=16 МиБ, max_parts=1024,
part_body_bytes=256 КиБ, user/global cache quota=48/64 МиБ. Payload собирается
один раз; повторная сборка после invalidation учитывается отдельно. SHA-256,
содержимое slices и EOF проверяются; повторная проверка sources/ACL сохранена.
Счётчики разделяют полное копирование payload и копирование slices, hashes,
JAM bytes, cache mutex wait/hold. RSS снимается каждые 2 мс: baseline,
выборочный peak, retained после освобождения; `ru_maxrss` — независимый
process high-water mark (байты на macOS, КиБ на Linux). Эти величины не
следует складывать с пиками отдельных буферов.

До reservation параллельная Assemble F=1 МиБ/Q=16 показала
15 347 712 байт учтённых assembly buffers при cache quota 3 145 728 байт
(`/tmp/ffido-assembly-before-reservation.log`). Cached quotas не ограничивали
одновременную материализацию. Добавлен отдельный transient pool с теми же
user/global quota values: Assemble резервирует 3×max_file_bytes до чтения,
Chunk — запрошенный размер до возврата, lease живёт вместе с результатом.
RAII освобождает credits на normal/error/cancel/EOF. Это admission budget
для encoded input/decoded output, а не обещание RSS cap: capacity, validation
scratch, metadata и allocator остаются отдельными наблюдениями. Публичные
размеры файлов/chunks и cached quotas не изменены; давление даёт явный
RESOURCE_EXHAUSTED без усечения. Resource fixture использует F=1/16 МиБ,
Q=1/4/16 и quotas=3F, проверяет отдельного user, cancel до отпускания owner,
повтор после отказа, поздний cache rejection, живой payload после eviction,
исчерпание credits удержанными Chunk и освобождение всех pools.

MCP: при удержанном serializer исходное удаление active call до сериализации
позволяло допускать следующие готовые models вне четырёх slots. Контрольное
возвращение старого порядка воспроизвело отказ новой регрессии
(`/tmp/ffido-model-before-test.log`); исправленный порядок удерживает slot
до serialize/enqueue, не удерживая active_mutex во время вывода. Существующие
лимиты 4 МиБ/32 queued responses и 512 КиБ на ответ сохранены. Probe отдельно
считает protobuf ByteSizeLong во время Encode, JSON string/key payload,
готовые models, сериализуемые models, capacity сериализованной строки,
queued wire bytes и queued capacity (включая текущую запись writer).
Это наблюдения конкретных представлений, не полный heap profiler.
Сценарии normal/oversized/EOF/closed stdout/flood/pending models повторяются
по 20 раз. После cleanup все текущие gauges обязаны быть нулевыми;
одновременно сериализуется одна model, очередь остаётся в прежнем бюджете.

Ранние неполные запуски сохранены: `build/hardening-measurements-20261115`
остановился на watchdog UUE fixture с повторной сборкой на каждом раунде;
fixture исправлен для измерения собственно Chunk.
`build/hardening-measurements-final-20261115` выявил cold overload
1000×100/Q=16 (DEADLINE_EXCEEDED). Новая measurement fixture учитывает
предусмотренные overload outcomes, не повышая deadlines; Q=1 остаётся
строго успешным, неизвестные ошибки приводят к failure. Прежние correctness
assertions не ослаблены. Эти два запуска не являются завершённой матрицей.

Дополнительный проход `build/hardening-measurements-complete-20261115`
не завершён: macOS вошла в Idle Sleep на 454 секунды (15:06:58–15:14:32),
что попало в steady-clock latency и watchdog; подтверждение —
`/tmp/ffido-measure-sleep-evidence.log`. Следующие проходы запускаются через
`caffeinate -i` (только на время команды, без смены постоянных настроек).
Проход `build/hardening-measurements-awake-20261115` воспроизвёл уже реальную
ошибку 16 МиБ/Q=16: истечение budget внутри JAM read возвращало kReadError,
а Chunk удалял исправный cached payload после неуспешной проверки источника.
Chunk теперь нормализует ошибку прерванного request в deadline/cancel и
сохраняет payload. Регрессия
`UueChunkInterruptedValidationPreservesPayloadAndReleasesReservation`
проверяет оба исхода, нулевые transient credits и retry по прежнему ID.
Остальные ошибки источника по-прежнему инвалидируют кеш.

### Завершённая матрица и численные результаты

`build/hardening-measurements-verified-20261115/report.json`: **50/50**,
`complete=true`, 20 повторов/раундов. Команда:
`caffeinate -i python3 scripts/hardening_measurements.py all --output build/hardening-measurements-verified-20261115`.
Debug, macOS 27.2.1 arm64, Apple clang 21.0.0, Python 3.15.2;
protobuf/gRPC/Abseil из `build/publication-deps/prefix`. Source SHA-256:
`6b3568067d1abd34ef6c011de9273fc4aae6cdc2cd3a46083b5e7a9ff6bab3a9`. Санитайзеры не участвовали в latency-замерах.

Каталог: агрегированные p50/p95, мс; throughput = успешные запросы / сумму wall time раундов.
SQL/JAM/bytes ниже — первый cold burst (не оценка). Wait — сумма metadata/JAM mutex/coordination wait, мс того же burst. Полные cold/warm counters каждого повтора — в JSON.

| Области×письма, Q, light | Cold p50/p95 | Warm p50/p95 | cold/warm req/s | Отказы | SQL / JAM opens / bytes | Wait ms |
|---|---:|---:|---:|---:|---:|---:|
| 1×100, 1, 0 | 3.03/3.16 | 0.72/0.75 | 200.4/384.7 | 0 | 5 / 1 / 17024 | 0.00 |
| 1×100, 1, 1 | 2.44/2.51 | 0.25/0.30 | 229.1/383.6 | 0 | 4 / 0 / 0 | 0.00 |
| 1×100, 16, 0 | 48.24/95.78 | 45.96/91.41 | 166.5/175.7 | 0 | 80 / 16 / 272384 | 813.42 |
| 1×100, 16, 1 | 3.39/3.71 | 0.98/1.16 | 3184.6/6102.9 | 0 | 64 / 0 / 0 | 14.34 |
| 1×100, 64, 0 | 82.55/182.97 | 74.89/175.39 | 316.6/324.2 | 0 | 320 / 64 / 1089536 | 5669.26 |
| 1×100, 64, 1 | 5.97/6.92 | 3.19/4.03 | 7324.4/13623.2 | 0 | 256 / 0 / 0 | 176.53 |
| 1×10000, 1, 0 | 29.16/29.38 | 26.68/26.99 | 33.3/36.2 | 0 | 104 / 1 / 1601024 | 0.00 |
| 1×10000, 1, 1 | 2.45/2.62 | 0.28/0.31 | 201.4/387.2 | 0 | 4 / 0 / 0 | 0.00 |
| 1×10000, 16, 0 | 249.57/473.83 | 254.28/474.00 | 33.0/33.0 | 0 | 1664 / 16 / 25616384 | 3549.34 |
| 1×10000, 16, 1 | 3.64/4.17 | 1.04/1.37 | 3174.8/6321.4 | 0 | 64 / 0 / 0 | 14.69 |
| 1×10000, 64, 0 | 919.20/1727.09 | 910.55/1724.98 | 35.1/35.3 | 0 | 6656 / 64 / 102465536 | 57801.87 |
| 1×10000, 64, 1 | 5.91/6.76 | 3.19/4.01 | 7714.7/13078.3 | 0 | 256 / 0 / 0 | 179.76 |
| 100×100, 1, 0 | 11.91/12.19 | 9.34/9.45 | 78.3/98.6 | 0 | 161 / 20 / 340480 | 0.02 |
| 100×100, 1, 1 | 3.75/3.90 | 1.54/1.58 | 201.1/383.1 | 0 | 141 / 0 / 0 | 0.00 |
| 100×100, 16, 0 | 66.62/112.34 | 109.55/134.81 | 157.1/120.1 | 0 | 2576 / 320 / 5447680 | 763.75 |
| 100×100, 16, 1 | 23.75/25.49 | 21.69/24.66 | 580.6/620.5 | 0 | 2256 / 0 / 0 | 301.90 |
| 100×100, 64, 0 | 494.10/598.92 | 491.56/595.11 | 105.2/106.1 | 0 | 10304 / 1280 / 21790720 | 21821.24 |
| 100×100, 64, 1 | 89.42/100.59 | 88.25/100.08 | 626.4/627.3 | 0 | 9024 / 0 / 0 | 5157.07 |
| 1000×100, 1, 0 | 21.55/21.90 | 18.56/18.79 | 44.1/49.6 | 0 | 1061 / 20 / 340480 | 0.04 |
| 1000×100, 1, 1 | 13.21/13.32 | 10.68/10.79 | 65.9/79.1 | 0 | 1041 / 0 / 0 | 0.03 |
| 1000×100, 16, 0 | 269.09/294.15 | 264.35/288.60 | 54.6/55.7 | 0 | 16976 / 320 / 5447680 | 3218.20 |
| 1000×100, 16, 1 | 175.68/189.03 | 175.19/187.78 | 84.1/84.4 | 0 | 16656 / 0 / 0 | 2398.57 |
| 1000×100, 64, 0 | 1081.42/1177.51 | 1076.83/1180.62 | 54.1/54.3 | 0 | 67904 / 1280 / 21790720 | 60650.47 |
| 1000×100, 64, 1 | 702.31/758.07 | 695.35/757.71 | 84.0/84.1 | 0 | 66624 / 0 / 0 | 41618.88 |

Существующий SQL batch зависит от числа batch/page, но прочие metadata/permission/profile запросы остаются видны: например, 1000 областей/Q=64 дают 67904 executions на burst. Эта работа добавляет измерения и не заявляет устранение всех N+1 или ускорение R2/R3.

UUE: p50/p95 всех запросов, мс; success/offered и throughput с учётом отказов. RSS peak/retained — МиБ. Full payload copied bytes во всех строках **0**; slices/JAM — МиБ, hold — суммарные мс cache mutex за 20 раундов.

| F МиБ, sources, C КиБ, Q | p50/p95 | Success/offered | req/s | slices / JAM МиБ | Hash calls / hold ms | RSS peak/retained |
|---|---:|---:|---:|---:|---:|---:|
| 1, 1, 16, 1 | 20.90/21.35 | 20/20 | 47.81 | 0.31 / 27.58 | 20 / 0.050 | 40.25/40.23 |
| 1, 1, 16, 4 | 46.24/95.68 | 80/80 | 42.16 | 1.25 / 110.32 | 80 / 0.171 | 40.52/40.41 |
| 1, 1, 16, 16 | 185.60/370.92 | 320/320 | 42.58 | 5.00 / 441.27 | 320 / 0.886 | 41.25/40.77 |
| 1, 1, 64, 1 | 20.99/21.67 | 20/20 | 47.24 | 1.25 / 27.58 | 20 / 0.062 | 40.31/40.30 |
| 1, 1, 64, 4 | 46.05/96.31 | 80/80 | 42.25 | 5.00 / 110.32 | 80 / 0.165 | 40.41/40.30 |
| 1, 1, 64, 16 | 186.36/371.45 | 320/320 | 42.54 | 20.00 / 441.27 | 320 / 1.140 | 48.61/48.12 |
| 1, 6, 16, 1 | 21.62/22.03 | 20/20 | 46.00 | 0.31 / 27.70 | 120 / 0.067 | 35.72/35.70 |
| 1, 6, 16, 4 | 55.91/106.52 | 80/80 | 38.99 | 1.25 / 110.80 | 480 / 0.207 | 35.89/35.78 |
| 1, 6, 16, 16 | 213.32/398.77 | 320/320 | 39.27 | 5.00 / 443.21 | 1920 / 1.299 | 36.62/36.14 |
| 1, 6, 64, 1 | 21.55/21.77 | 20/20 | 46.28 | 1.25 / 27.70 | 120 / 0.069 | 35.66/35.64 |
| 1, 6, 64, 4 | 63.20/108.50 | 80/80 | 37.77 | 5.00 / 110.80 | 480 / 0.200 | 35.81/35.70 |
| 1, 6, 64, 16 | 218.69/409.81 | 320/320 | 38.12 | 20.00 / 443.21 | 1920 / 1.381 | 36.45/35.97 |
| 16, 89, 16, 1 | 349.09/356.06 | 20/20 | 2.86 | 0.31 / 444.16 | 1780 / 0.251 | 130.38/130.36 |
| 16, 89, 16, 4 | 1110.28/1420.40 | 80/80 | 2.83 | 1.25 / 1776.64 | 7120 / 0.795 | 130.48/105.33 |
| 16, 89, 16, 16 | 4346.63/5003.34 | 215/320 | 2.15 | 3.36 / 6353.32 | 25402 / 3.324 | 131.28/89.25 |
| 16, 89, 64, 1 | 351.69/356.46 | 20/20 | 2.84 | 1.25 / 444.16 | 1780 / 0.233 | 130.36/130.34 |
| 16, 89, 64, 4 | 1155.61/1435.51 | 80/80 | 2.81 | 5.00 / 1776.64 | 7120 / 0.775 | 130.59/106.39 |
| 16, 89, 64, 16 | 4650.84/5001.71 | 198/320 | 1.98 | 12.38 / 6268.48 | 25051 / 3.246 | 132.39/89.03 |

Все UUE Q=1/4 завершили все запросы. При F=16 МиБ/Q=16 получены deadline 105/320 (C=16 КиБ) и 122/320 (C=64 КиБ); внутренних ошибок нет, reassemblies=0. Это ограничение пропускной способности текущей source validation, не выигрыш от быстрых отказов. Успешные latency отдельно сохранены в JSON. Перед prune payload 16 МиБ имеет capacity 25 165 823 байт; после cleanup live/cache bytes=0, retained RSS может оставаться высоким из-за allocator.

Ресурсный бюджет: для каждого F=1/16 МиБ при Q=1/4/16 admitted=1, pressure rejections=0/3/15. Peak reserved=3F, после cleanup=0. При F=1 МиБ/Q=16 assembly buffers peak снизился с 15 347 712 до 4 590 480 байт; это ограничение параллельной материализации ценой явных отказов, не обещание ускорения. При F=16 МиБ assembly peak=73 447 053 байт, credits=50 331 648: capacity/scratch подтверждают, почему credits нельзя называть RSS cap. Held payload после eviction=3F, его capacity≈4.5F; после освобождения readers/cache оба показателя нулевые.

MCP, максимум по 20 повторам каждого исхода (байты; JSON — string/key payload, serialized — capacity):

| Исход | Proto peak | JSON models | JSON bytes | Serialized models/bytes | Queue wire/capacity |
|---|---:|---:|---:|---:|---:|
| normal | 32942 | 1 | 230775 | 1/573439 | 427727/573439 |
| oversized | 65712 | 1 | 460150 | 1/1146879 | 322/479 |
| eof | 32942 | 1 | 230775 | 1/573439 | 427727/573439 |
| closed | 32942 | 1 | 230775 | 1/573439 | 427727/573439 |
| flood | 32942 | 2 | 234881 | 1/573439 | 609542/763872 |
| pending-models | 321 | 5 | 3960 | 1/2239 | 1180/2239 |

Пять JSON models в barrier-сценарии = четыре допущенных RPC и один ответ main loop об отказе; пятый RPC до backend не доходит. Capacity строки может превышать wire limit из-за роста allocator; очередь ограничивается wire bytes, эти две метрики намеренно разделены. Все текущие gauges после process cleanup нулевые. Нулевые gauges доказывают освобождение учитываемых объектов; retained RSS не доказывает утечку или её отсутствие сам по себе.

### Проверки окончательной реализации

- `./build.sh build` — Debug-сборка успешна.
- `FFIDO_TEST_HPT="$PWD/build/publication-deps/prefix/bin/hpt" CTEST_PARALLEL_LEVEL=4 python3 scripts/release/check_ctest.py build/backend` — 516/516, без skips, 90.38 с; `/tmp/ffido-measure-debug-hpt.log`.
- `python3 scripts/check_cpp.py --build-dir build/backend` — format и clang-tidy: 120 файлов/61 TU; `/tmp/ffido-measure-final-cpp.log`.
- `build/update-venv/bin/python -m unittest discover -s scripts/release -p 'test_*.py'` — 107 тестов; аналогично `scripts/update` — 64; `/tmp/ffido-measure-{python,update}-final.log`.
- `cmake --build build/backend-asan --parallel 4` и полный HPT gate с тем же HPT, `CTEST_PARALLEL_LEVEL=4`, для `build/backend-asan` — 516/516, без skips, 130.44 с; `/tmp/ffido-measure-asan-hpt.log`. Использован существующий согласованно инструментированный prefix, flags и зависимости не менялись.

После основной матрицы устранён compiler warning только в test probe:
`RssSampler rss` → `RssSampler rss{}` (та же default construction).
Debug/ASan/TSan пересобраны без этого warning. Численные результаты основной
матрицы относятся к указанному выше SHA; повтор MCP 20×6 на окончательном
helper — `build/hardening-measurements-probe-final-20261115/report.json`,
`complete=true`, source SHA
`a7973bf1b4cb54e3369b6b8a7cf633e332029ffeef20b1f4ed310ceea2497197`.
Production-код между этими двумя матрицами не менялся.

Runtime MCP/LLDB диагностика в этой работе не выполнялась: подходящий LLDB
MCP недоступен, Codegraph index для репозитория отсутствует. Использованы
исходники, управляемые CTest fixtures и CLI/sanitizers; индексы не создавались,
рабочие службы и FTN-данные не затрагивались.

TSan: `cmake --build build/backend-tsan --parallel 4`, затем CTest с
`--repeat until-fail:3` для `UueAssemblyMemoryFixture`,
`UueChunkInterruptedValidation`, `UueChunkMeasurementFixture`,
`UueExpiredPayloadHeldByReader`, `NearLimitOutputMemory`,
`CompletedModelsKeepAdmission`, `SmallPingAndErrorFloods`,
`OutputFloodTerminates`: 8 сценариев × 3 повтора прошли (172.90 с),
`/tmp/ffido-measure-tsan-focused.log`; новых sanitizer diagnostics нет.
Это focused-проверка текущих изменений, а не повтор полного TSan gate 7.3:
ранее описанные parallel cancellation failures этой отдельной задачи
не считаются объяснёнными или закрытыми.

Дополнительные результаты штатных fixtures:
Assemble 16 МиБ/Q=16: RSS baseline/peak/retained=93765632/214204416/214204416 байт; live/cache и reserved после cleanup=0.
Build 5000 областей: 20 повторов, p50=362.86 мс, p95=389.15 мс.
Обход 1000 областей при низком NOFILE: SQL=12010, JAM opens=1000, bytes=1024000, metadata/JAM mutex/coordination wait=378989/74280/404740 нс; исходные fd assertions пройдены.

Дополнительно `FFIDO_BENCH_FILE_BYTES=16777216 FFIDO_BENCH_PARALLEL=16
ctest --test-dir build/backend-asan --output-on-failure -R
'^ServicesTest.UueAssemblyMemoryFixture$'` — 1/1, 110.49 с,
`/tmp/ffido-measure-asan-near-limit.log`, без sanitizer diagnostics.

Итог текущего запроса: 5.1, 6.7 и 6.9 завершены, checklist **36/38**.
Открыты 6.4 (Android lifecycle/ровно один terminal result) и 7.3
(локализация ранее воспроизведённых parallel cancellation failures).
Полный Debug/HPT и ASan/HPT, focused TSan, Python, C++ проверки,
`openspec validate harden-code-quality-and-concurrency --strict` и
`git diff --check` успешны. Чужие изменения сохранены; generated/lock-файлы
в рамках текущего запроса не менялись. Архивирование, коммит, публикация
и развёртывание не выполнялись.

## Завершение hardening 6.4 и 7.3 (2026-11-15)

### Причина задержанного освобождения JAM после отмены

Исходный `GrpcKoiLargeTest.CancellationDuringLargeReadReleasesTheFileLease`
проверял только клиентский CANCELLED и последующий захват lease за 10 секунд.
Два исторических параллельных TSan failure сохранены выше. В новом контрольном
проходе четыре тяжёлых fixtures с `--parallel 4 --repeat until-fail:3`
не воспроизвели этот недетерминированный assertion
(`/tmp/ffido-lifecycle-tsan-repro.log`, 534.58 с). Это не доказательство исправления.

Причина установлена по исходникам и отдельной детерминированной регрессии:
`JamMessageBase` проверял active request при чтении заголовка, но не передавал
его в `ConvertText`; преобразование большого тела и побайтовая `DisplayText`
удерживали JAM lease до окончания всей работы. Клиентский CANCELLED не означал
остановку server worker. Тест
`CancellationDuringBodyConversionStopsBeforeTheWholePayload` прерывает budget
внутри конвертации, проверяет контролируемый отказ и полный retry. На исходном
коде он вернул всё письмо вместо отказа:
`/tmp/ffido-lifecycle-red-test.log`; исправленный прошёл вместе с codec/parser
regressions (`/tmp/ffido-lifecycle-green-test.log`).

`ConvertText` теперь проверяет переданный active predicate на каждом выходном
блоке 4096 байт, возвращает отдельный `TextError::kInterrupted` и освобождает
iconv через RAII. `ReadMessage` передаёт свой неизменяемый budget; service
различает cancel/deadline вместо внутренней ошибки. `DisplayText` тоже проверяет
budget, обрабатывает блоками по 4 КиБ и сохраняет CR/CRLF→LF, включая границу
блоков. Новая `DisplayTextNormalizesCrLfAcrossBlockBoundaries` проверяет данные.
Проверка освобождения lease усилена **10→1 секунда**, timeout не повышался.

Промежуточный полный TSan после добавления checkpoints выявил 16 больших
чтений, переставших укладываться в существующие 5 секунд из-за побайтовой
нормализации под sanitizer (`/tmp/ffido-lifecycle-tsan-full.log`). Этот failure
сохранён. Блочная нормализация устранила стоимость без ослабления assertions:
все 16 чтений по 30 МиБ UTF-8 снова успешны. Публичные deadlines, размеры,
протокол и granularность JAM locks не менялись. Это исправление отмены и
выявленной стоимости, не отчёт о произвольном ускорении production.

### Полные sanitizer и install gates

Существующие согласованные prefixes сохранены:
`build/asan-ubsan-dependencies/prefix` для ASan/UBSan и
`build/tsan-dependencies/prefix` для TSan, включая protobuf/gRPC/Abseil.
Сборки: `./build.sh build`, `cmake --build build/backend-asan --parallel 4`,
`cmake --build build/backend-tsan --parallel 4`.
Для каждого build-directory выполнен один и тот же HPT gate:

```sh
FFIDO_TEST_HPT="$PWD/build/publication-deps/prefix/bin/hpt" CTEST_PARALLEL_LEVEL=4 \
  python3 scripts/release/check_ctest.py build/backend-tsan
```

| Конфигурация | Результат текущего полного прохода | Время | Лог |
|---|---|---:|---|
| Debug | 518/518, без skips | 105.88 с | `/tmp/ffido-lifecycle-debug-full.log` |
| ASan/UBSan | 518/518, без skips | 222.20 с | `/tmp/ffido-lifecycle-asan-full.log` |
| TSan, parallel=4 | 518/518, без skips | 234.43 с | `/tmp/ffido-lifecycle-tsan-final-full.log` |

McpInstall прошёл во всех трёх наборах: установленный MCP реально запускался,
а не исключался из проверки. Новых suppressions, исключений тестов и повышений
timeout нет. Дополнительно в ASan и TSan прошли **12 cases × 3 повтора** с
`--parallel 4`: новое прерывание конвертации, большие чтения, UUE/crosspost
waiters, MCP flood и все ChangedFormat/MissingRecoveryOwner cases. Команда:

```sh
ctest --test-dir build/backend-tsan --output-on-failure -V --parallel 4 \
  --repeat until-fail:3 \
  -R 'CancellationDuringBodyConversion|CancellationDuringLargeRead|SixteenConcurrentLargeReads|CancelledUue|CancelledCrosspost|SlowOutput|Draft.*Cancel|OutputFloodTerminates|Pending.*Format|Changed.*Format|Unsupported.*Format'
```

Логи `/tmp/ffido-lifecycle-{asan,tsan}-focused.log`: ASan 14.52 с, TSan 43.09 с.
Шесть наблюдений cancel→захват/освобождение lease: ASan 11.96–23.38 мс,
TSan 5.27–268.74 мс, все в прежнем тестовом budget. Это наблюдения тестового
окружения, не новый SLA. LLDB MCP недоступен, Codegraph подтвердил отсутствие
индекса; использованы CLI/CTest и исходники, debugger-проверка не заявляется.

### Android lifecycle и сохранение файла

Native bridge теперь явно завершает старый MethodChannel result при detach.
До создания сессии detach отменяет preparation; поздний worker проверяет
operation ID и не может воскресить отменённую либо изменить новую операцию.
После публикации сессии старое окно получает `detached`, а новый bridge
восстанавливает её из private state. Worker использует application context,
а APK descriptor открывается до публикации session: удаление Dart staging
после detach не прерывает уже начатое копирование. Terminal callback атомарно
сверяет operation/session ID, сохраняет bounded outcome и очищает staging;
повторный или чужой broadcast игнорируется. После потери процесса недокопированная
неотправленная session abandoned с `unknown`, без ложного успеха.

`AndroidFileSaver` сохраняет прежний `org.ffido/files` contract и request code;
MainActivity передаёт ему callbacks/detach. Поля pending/bytes очищаются при detach; буфер уже начатой записи живёт до
завершения worker. Поздний worker обращается к bridge через weak reference и
не может завершить старый result дважды или очистить новую операцию. Ошибка
provider остаётся ошибкой; повтор разрешён. Старый detach удаляет только свой
messenger handler и не снимает handler нового владельца того же engine.

Постоянные native tests находятся в
`apps/frontend/android/app/src/androidTest/kotlin/io/github/hashev/ffido/NativeLifecycleTest.kt`.
Debug-only `LifecycleTestActivity` выполняет настоящую Activity recreation,
при этом границы запуска picker/permission и worker контролируются тестом.
Запись проверяется настоящим content resolver в MediaStore с exact bytes;
PackageInstaller sessions создаются настоящим SDK, terminal broadcasts
подаются управляемо. Это дополняет реальный системный installer A→B ниже,
а не заменяет его. Использован встроенный SDK InstrumentationTestRunner,
без новых Maven dependencies или test libraries в release APK.

Native проверка на отдельном `ffido_footer_api35`, **emulator-5554/API 35**:
permission denied/повтор callback, recreation при permission wait, queued worker
после detach рядом с новой операцией, session recovery/повтор broadcast,
недокопированная session после потери процесса, submitted session с новым окном,
picker cancel/recreation, error/retry записи, поздняя запись exact bytes и
смена handler owner. Новый result, старый result и installResult notification
считаются отдельно: recover-запрос не считается вторым завершением install.

```sh
JAVA_HOME="$PWD/build/hardening-java17/jdk-17.0.21+9/Contents/Home" \
  apps/frontend/android/gradlew -p apps/frontend/android \
  :app:assembleDebug :app:assembleDebugAndroidTest -Ptarget-platform=android-arm64
adb -s emulator-5554 install -r apps/frontend/build/app/outputs/apk/debug/app-debug.apk
adb -s emulator-5554 install -r apps/frontend/build/app/outputs/apk/androidTest/debug/app-debug-androidTest.apk
adb -s emulator-5554 shell appops set io.github.hashev.ffido REQUEST_INSTALL_PACKAGES deny
adb -s emulator-5554 shell am instrument -w -r \
  -e class io.github.hashev.ffido.NativeLifecycleTest \
  io.github.hashev.ffido.test/android.test.InstrumentationTestRunner
```

В PATH должны быть закреплённый Flutter 3.47.7 и SDK; команда `adb` относится
только к выбранному disposable emulator. При несовпадении тестовых сертификатов
предварительно удаляется только его искусственная установка FFIDO.
Явное `-e class` необходимо: автоматическое discovery старого SDK runner
сканировало весь Flutter APK и получило ANR до запуска тестов
(`/tmp/ffido-lifecycle-android-test.log`). Первое расширенное повторение
остановилось при appops allow→deny: Android штатно убил test process
(`REQUEST_INSTALL_PACKAGES changed`). Начальное deny теперь задаётся **до**
запуска instrumentation; это условие среды, не изменённое ожидание продукта.

### Android release A→B

Выполнен штатный helper на том же тестовом emulator с текущими lifecycle
исправлениями и эфемерным сертификатом:

```sh
build/update-venv/bin/python scripts/update/test_android_flow.py \
  --flutter /Users/yurik/development/flutter-3.47.7/bin/flutter \
  --sdk "$HOME/Library/Android/sdk" --serial emulator-5554 \
  --directory "$PWD/build/hardening-lifecycle-android-ab-20261115" \
  --java-home "$PWD/build/hardening-java17/jdk-17.0.21+9/Contents/Home" \
  --process-restart
```

`build/hardening-lifecycle-android-ab-20261115/result.json`: release
41001→41002 через системный installer, permission denial, pending confirmation,
installer cancel, отмена после SIGKILL/restart, foreign-key/foreign-id/same-version/
downgrade rejection, успешная замена. Preferences, secureSession и footerPreferences
сохранены. Лог `/tmp/ffido-lifecycle-android-ab.log`. Production keys не использованы,
Play Protect не проверялся. Физический телефон из adb inventory не затрагивался.

### macOS watcher lifecycle

`seenMessages` теперь пересекается с именами существующих coordination-файлов;
удалённые файлы не остаются в Set на всё время жизни updater. Имена/содержимое
сообщений и update protocol не менялись. Native probe
`apps/frontend/macos/RunnerTests/ManagedUpdaterLifecycleProbe.swift` компилирует
настоящие `ManagedUpdater.swift` и `LaunchProfile.swift` с закреплённым Sparkle
2.10.0 из существующего SwiftPM artifact. Изолированный QA bundle имеет отдельный
hash coordination directory; рабочие профили не изменяются.

Контрольная исходная версия (только доступность счётчика для probe изменена)
упала на `forget deleted messages`; исправленная: **20 циклов, 1000 сообщений,
peak Set=50, retained Set=0, 20 освобождённых watcher, fd 4→4, completion=20**.
Повторная отмена не увеличивает число completions. Build/test логи и test bundle —
`build/hardening-native-macos-lifecycle/`. Команда компиляции:

```sh
xcrun swiftc -parse-as-library -swift-version 5 \
  -F apps/frontend/build/macos/SourcePackages/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64 \
  -framework Sparkle -Xlinker -rpath -Xlinker "$PWD/apps/frontend/build/macos/SourcePackages/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64" \
  apps/frontend/macos/Runner/ManagedUpdater.swift \
  apps/frontend/macos/Runner/LaunchProfile.swift \
  apps/frontend/macos/RunnerTests/ManagedUpdaterLifecycleProbe.swift \
  -o build/hardening-native-macos-lifecycle/LifecycleProbe.app/Contents/MacOS/LifecycleProbe
```

Запускается этот executable; Info.plist QA bundle задаёт отдельный ID
`io.github.hashev.ffido.lifecycle-probe`. Probe использует main RunLoop и
настоящий DispatchSource watcher. Это проверка lifecycle/count/fd, не heap
profiler и не новая приёмка Sparkle A→B. Обычная
`flutter build macos --release` успешна (`/tmp/ffido-lifecycle-macos-release.log`).
Runtime probe выполнен на arm64; Android API 24/25 и macOS x86_64 runtime в этом
запросе повторно не проверялись. Windows/Linux lifecycle здесь не затронут.
Результаты сопоставлены с закрытыми Android/macOS пунктами `add-managed-updates`:
это дополнительные hardening regressions; его отдельная открытая 6.5 про systemd
не отмечалась и не дублировалась. Dart MCP не обнаружил запущенных приложений;
Dart `lib/` не менялся, native изменения проверены полными платформенными сборками.

### Окончательные native и общие проверки

Контроль Android: на время одного запуска подставлен исходный AndroidUpdater
из начального снимка; только сигнатура конструктора приняла тестовый executor
(исходная permission/detach логика не менялась). Тест recreation получил
`expected:<1> but was:<0>` — потерянный MethodChannel result.
`/tmp/ffido-lifecycle-android-before-test.log`. В finally окончательный файл
восстановлен, обе debug APK пересобраны и установлены; **10/10** native tests
снова прошли, 5.207 с (`/tmp/ffido-lifecycle-android-restored-test.log`).
Дополнительные кейсы проверяют cleanup handler старого владельца при разных
messengers и сохранение нового handler при общем messenger, для updater и saver.
Финальная Kotlin-сборка не имеет новых warnings;
`/tmp/ffido-lifecycle-android-restored-build.log`.

После instrumentation выполнено обычное `flutter build apk --release` с
закреплёнными Flutter/JDK и production entrypoint, без `--no-pub`:
`/tmp/ffido-lifecycle-android-release.log`, успешна, 58.1 MB. Это локальная
release build с тестовой подписью, не опубликованный/production-signed выпуск.
AAPT manifest и DEX проверены: component inventory совпадает с действующим
`android_audit.COMPONENTS`, LifecycleTestActivity/NativeLifecycleTest,
SDK test libraries и QA markers отсутствуют. Численный результат —
`build/hardening-lifecycle-android-release-check.json`. Последние изменения
cleanup messenger после A→B покрыты окончательными native tests и обычной
release APK; PackageInstaller flow после успешного A→B не менялся.

`python3 scripts/check_cpp.py --build-dir build/backend` — format/clang-tidy
**120 файлов/61 TU**, `/tmp/ffido-lifecycle-cpp.log`.
Штатные `build/update-venv/bin/python -m unittest discover` с
`-s scripts/update -p 'test_*.py'` и `-s scripts/release -p 'test_*.py'`:
**64/64** и **107/107**, `/tmp/ffido-lifecycle-python-{update,release}.log`.
`openspec validate harden-code-quality-and-concurrency --strict` и
`git diff --check` успешны. Итоговый diff сверён с начальным снимком:
чужие незавершённые изменения сохранены, lock/generated/toolchain не менялись,
локальные APK/JAM/SQLite/ключи и отчёты build не добавлены в Git.

Задачи **6.4 и 7.3 завершены**, итог hardening **38/38**. Открытых задач в этом
изменении нет. Ограничения отдельных неповторённых runtime-платформ и Play
Protect явно перечислены выше; исторические неуспехи не удалены. Изменение
не архивировалось, коммит, публикация и развёртывание не выполнялись.

## Архивирование hardening (2026-11-15)

Итоговые delta согласованы с реализованными и проверенными гарантиями:
jam-storage, mcp-server, user-identity, uue-attachments, client-updates.
Proposal и design отражают этот окончательный охват; 14 требований из пяти
capabilities синхронизированы с основными specs с сохранением прежних
Purpose, требований и сценариев. Новые гарантии не вводят миграцию/API,
численные результаты замеров и внутренние budgets остаются в design/отчёте.

До переноса `openspec status` подтвердил завершение всех артефактов,
`openspec list --json` — **38/38**. Строгая валидация change и каждой из пяти
основных specs прошла; `openspec validate --specs` до и после переноса —
**27/27**. Дополнительный глобальный `--strict` выявил прежние предупреждения:
описание «Массовая отметка прочитанности эхи» в message-access — 524 символа,
«FTN-цитирование ответа» в message-replies — 506. Оба файла побайтово совпадают
с HEAD и в этой работе не менялись; предупреждения не скрывались и не
исправлялись попутно. Логи — `/tmp/ffido-archive-validation-{all,specs}.log`,
`/tmp/ffido-archive-post-validation.log`.

Изменение перенесено в
`openspec/changes/archive/2026-11-15-harden-code-quality-and-concurrency/`.
Все 10 файлов, включая .openspec.yaml и исходный audit, сохранены; SHA-256
содержимого дерева до и после переноса совпадает. В активном списке остались
только add-offline-sync-reads и add-managed-updates, их задачи не менялись.
`git diff --check` прошёл. Код и тесты в этом проходе не менялись, сборки
повторно не запускались; результаты приёмки приведены в предыдущем разделе.
Коммит и публикация не выполнялись.


## Завершение add-managed-updates: systemd/launchd и HPT

Проверка 2026-11-15 закрывает 6.5. Linux: временная изолированная OrbStack VM
`ffido-systemd-qa-20261115`, Ubuntu 24.04.5 x86_64, настоящий PID 1 systemd 255
(255.4-1ubuntu8.18), без host mounts и SSH agent. Backend и HPT работают от
`ffido-qa`; managed root/releases принадлежат root и недоступны службе на запись,
состояние имеет режим 0700, заранее созданный instance lock — 0600.
macOS arm64: отдельные временные LaunchAgents текущего пользователя.
Чужие службы и рабочие данные не использовались.

Linux runtime взят из локального образа `ffido:local-rc-1.0.25`
(image ID `7f348c22b5a3`); macOS runtime установлен командой
`cmake --install build/backend --prefix "$PWD/build/systemd-update-qa-input/macos-bundle"`.
Новой компиляции C++ в этом проходе не было. A и B содержат один фактический
runtime, но отдельные полные комплекты, тестовые версии v1.0.0/41001 и
v1.0.1/41002 и временные Ed25519-подписи. Это проверка установленного dispatcher,
переключения bundle и supervisor, а не испытание двух разных реализаций сервера
или production release. Production metadata и ключи не менялись.
HPT Linux извлечён из кешированного Docker target native-dependencies;
ревизия `c2a91d64cee0e6cd357376d30c9285ee3f9c624f` сверена с dependency lock.
macOS использует `build/publication-deps/prefix/bin/hpt` той же ревизии.

Воспроизводимые команды (Linux выполняется внутри выделенной VM от root;
службы запускаются от непривилегированного пользователя):

```sh
/opt/ffido-qa-python/bin/python /opt/ffido-qa-input/source/scripts/update/test_service_flow.py   --bundle /opt/ffido-qa-input/linux-bundle   --directory /var/tmp/ffido-systemd-verified-20261115   --manager systemd --service-user ffido-qa --hpt /opt/ffido-qa-input/hpt

build/update-venv/bin/python scripts/update/test_service_flow.py   --bundle build/systemd-update-qa-input/macos-bundle   --directory build/managed-updates-service-macos-verified-20261115   --manager launchd --hpt build/publication-deps/prefix/bin/hpt
```

Оба прогона успешны: start A → TLS gRPC readiness → остановка HPT и backend →
единый backup → installed update apply B → start B → readiness → stop →
совместимый rollback A → start A → readiness → stop. Linux MainPID:
16129 → 17509 → 17560; macOS PID: 94468 → 94493 → 94507. На Linux проверен
фактический executable новой версии через /proc/MainPID/exe, unit прошёл
systemd-analyze verify. HPT выполнил два успешных scan под systemd и один под
launchd; искусственное письмо отмечено Sent, создан непустой локальный outbound
packet. Мейлер не запускался, публикации в FTN не было. Реальный systemd timer
остановлен раньше HPT service и backup; для launchd timer не применяется.

Проверены отказ apply при работающем backend, отказ readiness с неверным TLS
именем, SQLite integrity_check и schema 11, сохранение JAM, uploads, session key,
внешних config/TLS/HPT config и inode locks. Backup снят при остановленных
writers и полученном coordination lock; содержимое сверено хешами и SQLite
проверкой. Тестовые приватные TLS/auth файлы удалены после проверки. Все созданные
unit/timer/LaunchAgents выгружены; service-result.json записывается только после
успешной очистки и содержит qa_services_unloaded=true. Linux доказательства
скопированы в `build/managed-updates-systemd-verified-20261115/`, macOS — в
`build/managed-updates-service-macos-verified-20261115/`; эти локальные данные
не добавляются в Git. Выделенная VM удаляется после сохранения доказательств.

Начальные прогоны выявили ошибки QA-оснастки: кавычки в systemd WorkingDirectory,
непроходимый releases, неполный JAM catalog/header. Они исправлены, оба полных
сценария повторены успешно. Оснастка теперь берёт compatibility из BUILD.json
реального bundle вместо фиксации старой schema 9, проверяет настоящий PID 1,
ограничивает ожидания и пытается очистить все службы даже при ошибке одной.
Логи промежуточных и итоговых запусков: `/tmp/ffido-systemd-*-service*.log`,
`/tmp/ffido-systemd-{linux,macos}-verified.log`.

Текущие Python suites: update — **72/72**, release — **107/107**;
логи `/tmp/ffido-systemd-python-update-final.log` и
`/tmp/ffido-systemd-python-release.log`. py_compile и git diff --check прошли.
Обновлены README bootstrap, права, systemd unit, foreground/launchd,
stop→backup→apply→start→readiness и возобновление HPT только после готовности.
Полные C++/Flutter сборки и тесты повторно не запускались: прикладной код и
контракт в этом проходе не менялись. Других препятствий к архивированию не найдено.


### Архивирование add-managed-updates (2026-11-15)

Все артефакты завершены, CLI подтвердил **30/30** задач. Все 12 требований
трёх delta (client-updates, release-distribution, server-updates) уже поблочно
совпадают с основными specs; повторная запись не потребовалась. Более поздние
требования, сценарии и Purpose основных specs сохранены. Строгая валидация
изменения прошла; `openspec validate --specs --strict` — **27/27**, без
предупреждений. Изменение перенесено в
`openspec/changes/archive/2026-11-15-add-managed-updates/`; SHA-256 всех файлов,
включая .openspec.yaml, совпадает до и после переноса (локальный manifest:
`/tmp/ffido-systemd-archive-manifest.json`). Изолированная QA VM удалена после
копирования результатов; созданные службы выгружены. В активном списке осталось
только add-offline-sync-reads (0/19), оно не менялось. Чужие изменения сохранены;
локальные bundle, JAM/SQLite, ключи и build artifacts в Git не добавлялись.
Коммит, публикация и развёртывание не выполнялись.

## Завершение add-offline-sync-reads (2026-11-15)

Исходный чек-лист содержал 0/19. Сверка с текущим кодом показала отсутствие
новых wire-полей, capability, generation в ответах, NUMBER_ASCENDING и opt-in
raw-подполей: прежние архивные чтения и JamAccess были основой, но не реализацией
этого изменения. Все 19 задач реализованы и проверены; открытых задач и внешних
блокеров нет. Изменение остаётся активным для последующего согласования основных
specs и архивации; коммит, публикация и развёртывание не выполнялись.

| Задачи | Реализация и доказательство |
|---|---|
| 1.1–1.4 | Ровно семь новых полей и enum=3; номера/типы старых полей сохранены. Комментарии raw JAM отличают Local=0x1/Private=0x4 от FTS-0001. Login/RestoreSession объявляют capability. C++ descriptor/round-trip и Dart wire-теги/defaults/bytes/uint32; тесты неизвестных enum сохранены. |
| 2.1–2.2 | generation копируется из того же JamAccess в Conference с известной статистикой и ListMessages/GetThread/GetArchiveThread, включая пустые страницы. Лёгкий каталог не открывает JAM. Тесты заменяют файлы с прежними count/date и сверяют новый префикс ID во всех четырёх ответах. |
| 3.1–3.6 | Отдельная ветка обхода живых JAM-номеров, total=active_msgs, offset/limit/has_more. Строгий курсор, удалённые и крайние слоты, поздняя старая дата, пустая база, UINT32_MAX/переполнение, точные wire-статусы, отказ FindMessage/SearchArchiveMessages. Отравленный старый header доказывает отсутствие чтения на курсоре и ниже; ошибка внутри читаемого диапазона не скрывается. |
| 4.1–4.4 | include_subfields только на первой части нескрытого ответа; все LoID/high_id/повторы/пустые значения/NUL/невалидный UTF-8 и attributes2 со старшим битом сохраняются. Service и TLS RPC проверяют блок ровно 65536 и отказ 65537, collapse/reveal, прежний false и ошибку ненулевого offset. GetMessageTechnicalData не расширен. |
| 5.1–5.3 | Сборка, полный backend/release gate, C++ анализ, генерация, Dart format/analyze/полный suite с реальными RPC и HPT; итоговый diff проверен относительно снимка рабочего дерева до правок. |

Замена физических JAM-файлов сохраняет прежнюю защиту каталога: до его штатного
переоткрытия запрос отклоняется. Сервисный тест пересоздаёт каталог/services,
gRPC-тест перезапускает собственный тестовый сервер с новым каталогом и прежней
metadata. После этого generation меняется при неизменных count/date. Горячая
подмена файлов без переоткрытия не добавлялась, определение generation не менялось.
Первые focused-прогоны обнаружили неверное ожидание оснастки об автоматическом
переоткрытии и опечатку имени поля synthetic JAM header; оснастка исправлена,
итоговые проверки выполнены повторно без ослабления требований нового курсора.

Снимки всех столбцов read_status/history/reading_positions/personal_filters
(включая ревизии и предварительно заполненное состояние в gRPC fixture)
сравниваются до/после успешных, пустых и ошибочных запросов. Raw-тесты дополнительно
сверяют исходные JAM-файлы; персональное сворачивание и previews сохранены.
Межзапросный snapshot не обещается. README backend описывает поля и ошибки.

Текущие проверки:

- `(cd tools/proto && dart pub get --enforce-lockfile)`, штатная генерация и
  повторный `tools/proto/generate.sh --check`: успешно, protoc 36.2,
  protoc_plugin 25.1.0, lock-файлы и версии зависимостей не менялись.
- `./build.sh build`: успешно, существующая native Debug-конфигурация macOS.
- `FFIDO_TEST_HPT="$PWD/build/publication-deps/prefix/bin/hpt" ctest --test-dir
  build/backend --output-on-failure --parallel 4`: **526/526**, 81.52 с.
- `CTEST_PARALLEL_LEVEL=4 FFIDO_TEST_HPT="$PWD/build/publication-deps/prefix/bin/hpt"
  python3 scripts/release/check_ctest.py build/backend`: **526/526**, без skips;
  использован подготовленный pinned prefix publication-deps вместо отсутствующего
  release-deps. HPT c2a91d64cee0e6cd357376d30c9285ee3f9c624f сверён с revisions.json
  и dependency lock. Скрипт проверяет JUnit, обычный успешный CTest его не заменял.
- `python3 scripts/check_cpp.py --build-dir build/backend`: format/clang-tidy
  **121 файл / 61 translation unit**, успешно; существующие сообщения о
  suppressed diagnostics внешнего кода не являются новыми предупреждениями.
- Flutter 3.47.7 / Dart 3.13.5: `flutter pub get --enforce-lockfile`,
  `flutter analyze --no-pub` — без замечаний; `flutter test --no-pub` — **727**,
  без пропусков. Заданы FFIDO_E2E_BACKEND и FFIDO_TEST_HPT: обе реальные API E2E
  (private areas и point mailboxes/HPT) работают с собственным изолированным
  native сервером. `python3 scripts/check_dart.py --check` — успешно.
- `openspec validate add-offline-sync-reads --strict`, общий strict и
  `git diff --check`: успешно.

Логи текущей работы: `/tmp/ffido-offline-{proto-pub,build-verified,full-ctest,
release-ctest,cpp-verified,fe-pub,fe-analyze,fe-full,dart-contract,dart-format}.log`.
До правок сохранён снимок затрагиваемых файлов в `/tmp/ffido-offline-before/`;
собственный diff — `/tmp/ffido-offline-own.diff`. Generated Dart получен только
генератором; C++/descriptor регенерированы CMake. Существующие чужие правки
сохранены, новых зависимостей, миграций, UI, кеша или sync-клиента не добавлено.
Тестовые базы/ключи и сборочные артефакты не добавлялись в Git.

Codegraph MCP сообщил об отсутствии индекса; анализ выполнен по исходникам.
Dart MCP был вызван, но использует глобальный Dart 3.11.4 и не может разрешить
проект с SDK ^3.13.0; проверки выполнены CLI нужного установленного SDK.
Это ограничение MCP, не блокер реализации. Hot reload не применялся: изменения
lib/ ограничены generated. Нативная платформенная матрица Linux/Windows/iOS/Android,
браузерный gRPC-Web, ASan/UBSan и TSan в этом проходе не запускались; результаты
native macOS не выдаются за их проверку.


После окончательного review исправлено освобождение SQLite handle при ошибке
открытия в тестовом snapshot helper; повторная сборка и focused-проверки —
**23/23**, `/tmp/ffido-offline-{build-review,reviewed-tests}.log`.
Итоговый format/clang-tidy прошёл (121/61). Общая строгая валидация — **28/28**
(27 основных specs и текущее изменение). CLI подтвердил **19/19**, блокеров нет.


## Архивирование add-offline-sync-reads (2026-11-15)

Итоговые спецификации согласованы с реализацией и проверенными гарантиями:
восемь требований синхронизированы с api-transport (3), archive-research (2)
и conference-browsing (3). Все прежние Purpose, требования и сценарии сохранены.
В delta и основных specs явно закреплены независимые страницы без межзапросного
снимка и сохранение прежней защиты при физической замене JAM до переоткрытия.
Семантика архивного поискового продолжения и GetMessageTechnicalData сохранена.
Design отражает итог реализации; приёмка и её ограничения приведены выше.

До переноса CLI подтвердил завершение артефактов и **19/19** задач.
`openspec validate add-offline-sync-reads --strict` прошёл;
`openspec validate --all --strict` — **28/28**, без предупреждений.
Все delta-блоки поблочно совпадают с основными specs. Изменение перенесено в
`openspec/changes/archive/2026-11-15-add-offline-sync-reads/`; SHA-256 всех семи
файлов, включая .openspec.yaml, совпадает до и после переноса. Manifest:
`/tmp/ffido-offline-archive-manifest.json`, лог валидации:
`/tmp/ffido-offline-archive-validation.log`.

В этом проходе менялись только спецификации и отчётные артефакты, прикладной код
и тесты не менялись, сборки повторно не запускались. Результаты 526 backend и
727 Flutter относятся к предшествующему проходу реализации. Чужие изменения
сохранены; коммит, публикация и развёртывание не выполнялись.


После переноса `openspec list --json` подтвердил отсутствие активных изменений;
`openspec validate --specs --strict` — **27/27**, без предупреждений;
`git diff --check` прошёл. Лог: `/tmp/ffido-offline-archive-post-validation.log`.

## Интеграция master в незакоммиченную 1.0.27 (2026-11-15)

В рабочее дерево ветки `codex/adaptive-client-layouts-1.0.23` объединён master
`d90a2774ea296ac11894d431465feb51f7e53983`; версия сохранена как `1.0.27+1064`.
Коммит слияния, push, тег и публикация не выполнялись. Исходное дерево с untracked
сохранено в резервном stash и `build/master-integration-1.0.27/`.

Сохранены опубликованные CI/package/native lifecycle исправления, локальные
offline-sync и измерения ресурсов. Writer MCP использует очередь JSON из master:
oversized ответ отклоняется до большой сериализации, reader не блокируется ею.
Локальные тесты уточнены для этой границы и для reservation готового UUE-ответа;
проверки quota, однократной доставки terminal outcome и освобождения ресурсов
не отключались. Параметризованные матрицы master и три дополнительные локальные
UUE memory fixtures сохранены. Дублирующие активные OpenSpec-копии удалены только
после побайтового сравнения с уже существующими локальными архивами.

Актуальные проверки этого объединённого дерева:

- `./build.sh build`, полный `scripts/release/check_ctest.py build/backend`
  с закреплённым HPT: **544/544**, без пропусков, 193.58 с. Финальная пересборка
  и focused-проверки контрактов/offline-sync/UUE/MCP: **27/27**.
- `scripts/check_cpp.py --build-dir build/backend`: format/clang-tidy,
  **123 файла / 61 translation unit**, успешно.
- Flutter 3.47.7 / Dart 3.13.5: lockfile pub get, analyze, полный suite
  с реальными изолированными API E2E: **727/727**, Dart format и proto check прошли.
- Python 3.12: release tools **107**, update tools **73** — успешно.
- Native macOS lifecycle XCTest: **1/1**; Android API35 ARM64 instrumentation:
  **10/10**, отдельный read-only emulator остановлен после проверки.
- Release-сборки macOS и Android прошли; обе содержат **1.0.27 / 1064**.
  Android использует локальную debug-подпись и не подготовлен к публикации.
- OpenSpec strict: **27/27**, активных изменений нет; diff-check прошёл.

Логи и отчёт находятся в `build/master-integration-1.0.27/`. Нативная среда —
macOS с Xcode 27.2 и существующим dependency prefix; проверка backend baseline
macOS 15, Linux/Windows release-матрица и публичные подписи в этом проходе
не выполнялись. Исторические результаты выше не подменяют эти ограничения.


## UX читателя: воспроизведение, 14 декабря 2026

Изменение `improve-reading-reply-usability`. Runtime через Dart MCP на старте
не обнаружен; Codegraph сообщил отсутствие индекса. Тестовый runner Dart MCP
использовал Flutter 3.41.6/Dart 3.11.4 и остановился на SDK constraint.
Проверки выполняются установленным закреплённым
`/Users/yurik/development/flutter-3.47.7/bin/flutter` (Dart 3.13.5), без смены lock-файла.

Исходное воспроизведение: `test/widgets/reply_context_test.dart`,
`flutter test --no-pub test/widgets/reply_context_test.dart` из `apps/frontend`.
Чтение второй страницы → обычный ответ → локальное сохранение: исчезал оригинал;
при сетевом сбое повтор обновления также терял выбор. Все четыре первоначальные
проверки EchoArea/Netmail × успех/ошибка воспроизвели нарушение.
После разделения отправки и обновления списка семь проверок проходят:
эха, Netmail, цепочка с ошибкой и без неё, отмена и сохранение ответа из поиска.
Количество чтений тела после ответа не увеличивается, повтор обновления не
создаёт новый CreateMessage. Это widget-проверка с FakeTransport, не публикация в FTN
и не подтверждение runtime-проверки на устройстве.


### Ручная приёмка читателя и ответов

Для change `improve-reading-reply-usability` пункты 5.4 и 6.2 требуют отдельной
приёмки в подготовленной тестовой сессии. Widget tests не доказывают работу
TalkBack/VoiceOver или Telegram Mini App. При дополнительном подключении окружения
14 декабря 2026 запущен Android 15/API 35 (`ffido_footer_api35`, `emulator-5554`),
доступны также macOS и Chrome. Изолированный TLS backend и gRPC-Web gateway
проверены штатным acceptance harness. Две ранее пропущенные E2E отдельно прошли
с `FFIDO_E2E_BACKEND`/`FFIDO_TEST_HPT`; это не повтор полного набора.
iOS и настоящая тестовая сессия Mini App пока не подключены. TalkBack установлен
на эмуляторе, но ручной обход с диктором пока не выполнен.

1. Открыть полное приложение отдельным QA-профилем на тестовом сервере, подготовить
   длинную эху с повторяющимися темами, Netmail, вложение и свернутое письмо.
   Проверять обычный браузер и Mini App отдельно, не использовать рабочие FTN-базы.
2. В светлой и тёмной теме, при 100% и 200%, пройти клавиатурой/диктором
   избранное → область → письмо → ответ. Должны озвучиваться названия, выбранная
   строка, доступность команд и назначение; фокус не закрывается панелями.
3. Проверить телефон/короткий экран с клавиатурой и широкий экран: при 1440/100%
   доступны две панели, при 1440/200% — одна. Изменить ширину через 599/600 и
   1023/1024, вернуть окно обратно: прежний фрагмент текста и ID строки сохранены.
4. Сократить FTN-цитату, написать ответ между строками, отменить редактор,
   затем сохранить ответ на изолированном сервере. Должен остаться оригинал;
   последующие «К списку»/Back сохраняют список, следующий Back возвращает каталог.
5. Выбрать личный ответ и ответ в другую область, проверить подписи аудитории,
   цитирование и подтверждение Netmail → эха. Неизвестный результат замораживает
   прежнюю операцию; ни смена компоновки, ни повтор обновления списка не публикуют письмо.
6. Имитировать сетевую ошибку только в QA-сервисе, проверить сохранность ввода,
   повтор и различие между подтверждённым сохранением и неудачным обновлением.
   При смене профиля, отзыве доступа и смене поколения старое тело не возвращается.
7. Повторить с reduced motion; зафиксировать ОС, размеры, тему, масштаб,
   используемый диктор и фактический результат в `docs/manual-test-results.md`.

Нативный автоматический сценарий без сервера находится в
`apps/frontend/integration_test/reader_usability_test.dart`. Для инспекции можно
запустить из `apps/frontend` закреплённым Flutter:

```sh
flutter --print-dtd run -d macos \
  --target integration_test/reader_usability_test.dart \
  --dart-define=FFIDO_UX_INSPECT=true \
  --dart-entrypoint-args=--profile=codex-ux-test
```

Флаг инспекции оставляет тестовый читатель на 60 секунд. DTD/VM URI берутся только
из вывода этого процесса. Результат можно собрать существующим драйвером:

```sh
flutter drive -d macos --use-existing-app='<VM Service URI из этого запуска>' \
  --driver=test_driver/reader_acceptance.dart \
  --target=integration_test/reader_usability_test.dart --keep-app-running
```

В режиме `flutter run` нативный `integration_test` plugin может сообщать, что
результат не захвачен платформенным runner; здесь доказательство — ответ
`integrationDriver` «All tests passed». Binding поддерживает диагностический
MCP, но не его команды `tap`/`scrollIntoView`: действия выполняет WidgetTester.
После проверки завершить только этот процесс через `q`. Production release
пересобрать штатной командой после integration-сценария по правилам FE.


Итог этого apply: полный набор 838 PASS/2 SKIP, четыре browser-проверки,
нативная fixture через integrationDriver, Web/macOS release, analyzer, форматирование
и строгая валидация OpenSpec выполнены. Подробные результаты и ограничения
записаны в разделе от 14 декабря 2026 в `docs/manual-test-results.md`.
Два ручных пункта OpenSpec остаются открытыми до фактической приёмки.
