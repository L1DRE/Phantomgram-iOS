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
| `sendOfflinePacketAfterOnline` | после действий, которые сервер считает «онлайном» (отправка сообщения), сразу шлёт `account.updateStatus(offline: true)` | ✅ этот порт | `PhantomPresence.swift`, вызов из `PendingMessageManager.applySent*`; «Оффлайн после отправки», включается вместе с режимом призрака |
| `markReadAfterAction` | помечает чат прочитанным после своего действия | ✅ этот порт | `markReadOnSend` теперь также при реакции (`MessageReactions.swift`) и голосовании в опросе |
| `useScheduledMessages` | в режиме призрака сообщение уходит как отложенное на «сейчас + несколько секунд»: сервер публикует его сам и не показывает автора в сети | ✅ этот порт | `phantomGhostOutgoingMessages` (`PhantomOutgoing.swift`): +12 с, кроме Избранного, секретных чатов, платных/уже отложенных |
| `sendWithoutSound` (никогда / в призраке / всегда) | отправляет без звука (`silent`) | ✅ этот порт | там же; «Без звука: никогда / когда скрыт «в сети» / всегда» |
| `suggestGhostModeBeforeViewingStory` | спрашивает перед открытием истории, включить ли призрак | ❌ | не сделано: истории открываются из 9 мест, а просмотр отмечается сразу при показе; честный вопрос «до» требует переделки просмотрщика. Пока — «Скрывать просмотр историй» |
| исключения по чатам | Desktop: per-chat; у Phantom — «не скрываться в этом чате» | ✅ `ghostExceptions`, профиль | — |
| `useGlobalGhostMode` / `ghostAccounts` | отдельные настройки призрака для каждого аккаунта | ❌ настройки Phantom общие на устройство | ⛔ пока: потребует переноса `PhantomSettings` на per-account хранилище |
| `*Locked` флаги | блокировка отдельных пунктов при переключении | ❌ | ⛔ не нужно: у Phantom мастер-переключатель меняет все пункты разом |
| переключатель призрака в меню/трее | быстрый переключатель | ✅ встряхивание, ярлык в профиле | — |

## 2. История сообщений

| Функция | Что делает | Phantomgram | План / где |
|---|---|---|---|
| `saveDeletedMessages` | удалённые сообщения остаются в ленте с пометкой | ✅ `PhantomDeletedMessageAttribute`, `phantomKeepDeletedMessages`, 🗑 у времени | — |
| `saveMessagesHistory` | хранит прежние версии отредактированных сообщений; история из меню сообщения | ✅ `PhantomEditHistoryMessageAttribute`, пункт «История правок» в контекстном меню | — |
| `saveForBots` | сохранять ли удалённое в чатах с ботами | ✅ этот порт | `saveDeletedInBotChats`, по умолчанию вкл (как Android и прежнее поведение Phantom) |
| `deletedMark` / `editedMark` | своя пометка удалённых/изменённых сообщений | ✅ этот порт | `PhantomSettings.deletedMark`, `editedMark` (пусто — стандартное слово) |
| `semiTransparentDeletedMessages` | удалённые сообщения полупрозрачные | ❌ | потом (`ChatMessageItemView`, нужен визуальный прогон) |
| список удалённых в чате | Desktop: «удалённые сообщения» из профиля чата | ✅ этот порт | профиль → «Удалённые сообщения (N)» |
| `saveMedia*` (Android) | скачивает медиа, чтобы удалённое сообщение сохранило файл | 🟡 медиа остаётся, только если уже загружено | потом |
| `saveFormatting`, `saveReactions` (Android) | сохранять форматирование/реакции у удалённых | ✅ сообщение хранится целиком в Postbox | — |
| чаты, из которых выгнали/забанили | сохранять историю | ❌ | ⛔ пока: Postbox чистит историю канала при потере доступа, нужен отдельный механизм |
| TTL-медиа: «не исчезать»/кнопка истечения | | ✅ `keepDisappearingPhotos` (фото) | видео — потом |

## 3. Фильтры и теневой бан

| Функция | Что делает | Phantomgram | План / где |
|---|---|---|---|
| `filtersEnabled` + regex-фильтры | скрывает входящие сообщения, текст которых совпадает с регулярным выражением | ✅ этот порт | `PhantomFilters.swift`, `ChatHistoryEntriesForView.swift`, `PhantomFiltersController.swift`; открытый чат перестраивается сразу |
| `filtersEnabledInChats` / фильтры чата | фильтры для отдельного чата и исключения | ✅ этот порт | профиль → «Фильтры чата» (исключений из глобальных фильтров нет) |
| `regexFiltersCaseInsensitive` | регистр | ✅ этот порт | по умолчанию без учёта регистра, переключается у фильтра |
| `shadowBanIds` | локально скрывает все сообщения выбранных пользователей | ✅ этот порт | `PhantomFilters.shadowBanned`, переключатель в профиле, список в экране фильтров |
| `hideFromBlocked` | скрывает сообщения заблокированных в группах | ❌ | потом (нужен список блокировок во view) |
| «Добавить фильтр» в контекстном меню | | ✅ этот порт | «Скрывать похожие» (когда фильтры включены) |
| `filterZalgo` | убирает «залго» из текста | ❌ | потом |

## 4. Контекстное меню сообщения

| Функция | Phantomgram | План |
|---|---|---|
| «Скрыть» (только у себя) | ✅ этот порт | «Скрыть у себя»: id в `PhantomFilters`, сервер не трогается; вернуть — профиль → «Фильтры чата» |
| Детали сообщения | ✅ «Детали сообщения» | — |
| История правок | ✅ | — |
| Повторить сообщение (+1) | ✅ этот порт | «Повторить»: пересылка без имени; в защищённых чатах — только текст |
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
| `streamerMode` | ✅ этот порт | слой главного окна помечается защищённым (`setLayerDisableScreenshots`): в скриншотах/записи/трансляции чёрный; **проверить на устройстве** |
| `hideNotificationBadge` / `hideNotificationCounters` | ❌ | не сделано: счётчик ставит и расширение уведомлений, которое не видит `UserDefaults.standard` приложения; нужен перенос настроек в app group. Пока — системные настройки уведомлений → «Наклейки» |
| `showGiftButtonInMessageField` | ✅ `hideGiftButton` | — |
| `localPremium` | ❌ | ⛔ не переносим: подделка платного статуса на клиенте |
| `hideSimilarChannels` / `collapseSimilarChannels` | ✅ этот порт (скрытие) | «Скрыть похожие каналы»: рекомендации в ленте канала не загружаются; вкладка в профиле канала остаётся |
| `disableCustomBackgrounds`, `messageBubbleRadius`, `removeMessageTail`, `avatarCorners`, `wideMultiplier`, `monoFont`, `materialSwitches` | ❌ | ⛔ Desktop-специфичная вёрстка; часть есть в стоковых настройках оформления iOS |
| `hidePremiumStatuses` | ❌ | потом |
| `showOnlyAddedEmojisAndStickers`, `unlimitedRecentStickers` | ❌ | потом |
| `disableOpenLinkWarning` | ⛔ | не переносим: предупреждение защищает от фишинга и ссылок с логином в адресе |
| `disableGreetingSticker` | ✅ этот порт | «Без стикера-приветствия» в пустых личных чатах (приветствие Business остаётся) |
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

## Что сделано в этом порте (ветка `ayugram-port`)

Строки «✅ этот порт» выше, по коммиту на функцию. **Ничего из этого не собрано**: машина без Xcode/Bazel,
код проверен чтением и по типам; сборку выполняет CI. Требуют проверки на устройстве:

- отправка отложенными (+12 с): сообщение 12 секунд лежит в «Отложенных», затем публикуется сервером;
- режим стримера: работает ли пометка защищённого слоя на всём окне (на отдельных медиа она работает);
- фильтры: скорость больших чатов (regex проверяется на каждом входящем сообщении при каждом обновлении ленты;
  выражения компилируются один раз после изменения).

Новые настройки (`PhantomSettings`, `PhantomFilters`) входят в резервную копию «Скопировать настройки».
