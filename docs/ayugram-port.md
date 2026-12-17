# Перенос функций AyuGram в Phantomgram (iOS)

Сверка поведения AyuGram (AyuGramDesktop `ayu_settings.h`, AyuGram4A `AyuConfig.java`, README обоих
репозиториев, GPL-3) с тем, что уже есть в Phantomgram (ветка `phantomgram`, мод 1.4). Переносится только
**поведение**: код пишется заново на Swift под Postbox/TelegramCore/Display, брендинг остаётся Phantomgram
(никаких названий, иконок и текстов AyuGram).

Обозначения: ✅ есть · 🟡 частично · ❌ нет · ⛔ не переносим (причина в примечании).
«План» — где реализуется; «→ этот порт» — сделано в ветке `ayugram-port` отдельным коммитом.

## 1. Режим призрака

| Функция AyuGram (ключ) | Что делает | Phantomgram | План / где |
|---|---|---|---|
| `sendReadMessages` | не шлёт `messages.readHistory` / `channels.readHistory` / `readDiscussion` | ✅ `PhantomSettings.sendReadMessages`, `SynchronizePeerReadState.swift`, `ReplyThreadHistory.swift` | — |
| `sendReadStories` | не шлёт `stories.readStories` / `incrementStoryViews` | ✅ `sendStoriesSeen`, `Stories.swift`, `ManagedSynchronizeViewStoriesOperations.swift` | — |
| `sendOnlinePackets` | `account.updateStatus(offline: false)` не отправляется | ✅ `ManagedAccountPresence.swift` | — |
| `sendUploadProgress` | не шлёт `messages.setTyping` (печатает / загружает / записывает) | ✅ `sendTyping`, `ManagedLocalInputActivities.swift` (все виды активности) | — |
| прослушивание (Android: часть ghost) | не шлёт `messages.readMessageContents` | ✅ `sendContentConsumed` | — |
| `sendOfflinePacketAfterOnline` | после действий, которые сервер считает «онлайном» (отправка сообщения), сразу шлёт `account.updateStatus(offline: true)` | ❌ | → этот порт: `PendingMessageManager` после успешной отправки, `PhantomSettings.sendOfflineAfterOnline` |
| `markReadAfterAction` | помечает чат прочитанным после своего действия | 🟡 `markReadOnSend` — только при отправке сообщения (реакции/голосования не читают) | расширение на реакции — потом |
| `useScheduledMessages` | в режиме призрака сообщение уходит как отложенное на «сейчас + несколько секунд»: сервер публикует его сам и не показывает автора в сети | ❌ | → этот порт: `phantomPreparedOutgoingMessages` добавляет `OutgoingScheduleInfoMessageAttribute` |
| `sendWithoutSound` (никогда / в призраке / всегда) | отправляет без звука (`silent`) | ❌ | → этот порт: `NotificationInfoMessageAttribute(.muted)` там же |
| `suggestGhostModeBeforeViewingStory` | спрашивает перед открытием истории, включить ли призрак | ❌ | потом (story viewer) |
| исключения по чатам | Desktop: per-chat; у Phantom — «не скрываться в этом чате» | ✅ `ghostExceptions`, профиль | — |
| `useGlobalGhostMode` / `ghostAccounts` | отдельные настройки призрака для каждого аккаунта | ❌ настройки Phantom общие на устройство | ⛔ пока: потребует переноса `PhantomSettings` на per-account хранилище |
| `*Locked` флаги | блокировка отдельных пунктов при переключении | ❌ | ⛔ не нужно: у Phantom мастер-переключатель меняет все пункты разом |
| переключатель призрака в меню/трее | быстрый переключатель | ✅ встряхивание, ярлык в профиле | — |

## 2. История сообщений

| Функция | Что делает | Phantomgram | План / где |
|---|---|---|---|
| `saveDeletedMessages` | удалённые сообщения остаются в ленте с пометкой | ✅ `PhantomDeletedMessageAttribute`, `phantomKeepDeletedMessages`, 🗑 у времени | — |
| `saveMessagesHistory` | хранит прежние версии отредактированных сообщений; история из меню сообщения | ✅ `PhantomEditHistoryMessageAttribute`, пункт «История правок» в контекстном меню | — |
| `saveForBots` | сохранять ли удалённое в чатах с ботами | 🟡 сохраняется всегда | → этот порт: `PhantomSettings.saveForBots` (по умолчанию выкл, как в Desktop) |
| `deletedMark` / `editedMark` | своя пометка удалённых/изменённых сообщений | 🟡 фиксированная 🗑 | → этот порт: настраиваемая пометка удалённых |
| `semiTransparentDeletedMessages` | удалённые сообщения полупрозрачные | ❌ | потом (`ChatMessageItemView`, нужен визуальный прогон) |
| список удалённых в чате | Desktop: «удалённые сообщения» из профиля чата | 🟡 общий журнал в настройках | → этот порт: журнал, отфильтрованный по чату, из профиля |
| `saveMedia*` (Android) | скачивает медиа, чтобы удалённое сообщение сохранило файл | 🟡 медиа остаётся, только если уже загружено | потом |
| `saveFormatting`, `saveReactions` (Android) | сохранять форматирование/реакции у удалённых | ✅ сообщение хранится целиком в Postbox | — |
| чаты, из которых выгнали/забанили | сохранять историю | ❌ | ⛔ пока: Postbox чистит историю канала при потере доступа, нужен отдельный механизм |
| TTL-медиа: «не исчезать»/кнопка истечения | | ✅ `keepDisappearingPhotos` (фото) | видео — потом |

## 3. Фильтры и теневой бан

| Функция | Что делает | Phantomgram | План / где |
|---|---|---|---|
| `filtersEnabled` + regex-фильтры | скрывает входящие сообщения, текст которых совпадает с регулярным выражением | ❌ | → этот порт: `PhantomFilters` (TelegramCore), проверка в `chatHistoryEntriesForView`, экран фильтров |
| `filtersEnabledInChats` / фильтры чата | фильтры для отдельного чата и исключения | ❌ | → этот порт: фильтр с привязкой к чату, вход из профиля |
| `regexFiltersCaseInsensitive` | регистр | ❌ | → этот порт: флаг у фильтра |
| `shadowBanIds` | локально скрывает все сообщения выбранных пользователей | ❌ | → этот порт: `PhantomSettings.shadowBanned`, переключатель в профиле пользователя |
| `hideFromBlocked` | скрывает сообщения заблокированных в группах | ❌ | потом (нужен список блокировок во view) |
| «Добавить фильтр» в контекстном меню | | ❌ | → этот порт: пункт меню создаёт фильтр из текста сообщения |
| `filterZalgo` | убирает «залго» из текста | ❌ | потом |

## 4. Контекстное меню сообщения

| Функция | Phantomgram | План |
|---|---|---|
| «Скрыть» (удалить только у себя локально) | ❌ | → этот порт: удаление `forLocalPeer` |
| Детали сообщения | ✅ «Детали сообщения» | — |
| История правок | ✅ | — |
| Повторить сообщение (+1) | ❌ | потом |
| Сообщения пользователя (поиск по автору) | ✅ в стоковом клиенте есть поиск по участнику | — |
| Снимок сообщения (message shot) | ❌ | ⛔ пока: отдельный рендер-экран, большой объём |

## 5. Интерфейс и приватность

| Функция | Phantomgram | План |
|---|---|---|
| `disableAds` | ✅ `hideSponsoredMessages` | — |
| `disableStories` | ✅ `hideStories` | — |
| `showPeerId` (Bot API / Telegram API) | ✅ ID в формате Bot API + DC | — |
| `showMessageSeconds` | ✅ | — |
| `stickerConfirmation` / `gifConfirmation` | ✅ | — |
| `voiceConfirmation` / `roundConfirmation` | 🟡 `previewVoiceMessages` (прослушать до отправки) | — |
| `streamerMode` | ❌ | → этот порт: скрывает содержимое окна при записи экрана/трансляции (iOS `UIScreen.isCaptured`) |
| `hideNotificationBadge` / `hideNotificationCounters` | ❌ | → этот порт: не показывать счётчик на иконке приложения |
| `showGiftButtonInMessageField` | ✅ `hideGiftButton` | — |
| `localPremium` | ❌ | ⛔ не переносим: подделка платного статуса на клиенте |
| `hideSimilarChannels` / `collapseSimilarChannels` | ❌ | потом |
| `disableCustomBackgrounds`, `messageBubbleRadius`, `removeMessageTail`, `avatarCorners`, `wideMultiplier`, `monoFont`, `materialSwitches` | ❌ | ⛔ Desktop-специфичная вёрстка; часть есть в стоковых настройках оформления iOS |
| `hidePremiumStatuses` | ❌ | потом |
| `showOnlyAddedEmojisAndStickers`, `unlimitedRecentStickers` | ❌ | потом |
| `disableOpenLinkWarning` | ❌ | потом |
| `disableGreetingSticker` | ❌ | потом |
| `hideAllChatsFolder` | ❌ | потом |
| `spoofWebviewAsAndroid`, `increaseWebview*` | ❌ | ⛔ Desktop-специфично |
| `translationProvider` | 🟡 стоковый переводчик | ⛔ внешние API |
| пункты бокового меню (drawer) | — | ⛔ у iOS нет drawer |
| скрытие из переключателя приложений | ✅ `appSwitcherCover` | — |
| локальные заметки о пользователях | ✅ (своя функция Phantom) | — |

## 6. Прочее Android

| Функция | Статус |
|---|---|
| AyuSync (синхронизация через свой сервер) | ⛔ требует серверной части |
| `keepAliveService`, `WALMode` | ⛔ специфика Android |
| скриншоты в секретных чатах | ✅ частично: `bypassCopyProtection` для обычных чатов; секретные — iOS не позволяет обойти системное уведомление |
| отключение crash-отчётов | ⛔ не применимо |

## Что сделано в этом порте

Отмечено «→ этот порт» выше; итог, что собрано и что нет, — в отчёте сессии. **Ничего из этого не собрано**:
машина без Xcode/Bazel, проверка — чтением и по типам; сборку выполняет CI.
