# Google-вход на iOS

В проект добавлены официальный GoogleSignIn / GoogleSignInSwift 9.0.0 через Swift Package Manager, кнопка на входе и регистрации, возврат через URL и передача Google ID token в существующий POST /auth/google. Учётная запись и прогресс общие с Android.

## Текущая конфигурация

1 октября 2026 создан клиент DuelRush iOS, тип iOS, в существующем проекте citric-biplane-506422-r0. Bundle ID: com.duelrush.app. Client ID: 208579853938-ql2bjnr6bqs8c51lr6d4v5ktmu77g6ul.apps.googleusercontent.com. Он записан в DuelRush/Resources/SignIn.xcconfig вместе с обратной URL-схемой; обе сборки Xcode используют этот файл. Web client ID общий с Android и не изменён.

Google Cloud Audience уже имеет статус In production / External. В консоли есть предупреждение о проверке для чувствительных/ограниченных разрешений проекта; новые разрешения для iOS не добавлялись. Настройки Google созданы; реальный сценарий авторизации ещё не проверен на Mac/iPhone. Если поменяется Bundle ID, потребуется соответствующий iOS OAuth client. App Store ID и Apple Team ID пока не заданы в Google Cloud; несуществующие значения не подставлялись.

Для перенастройки или проверки:

1. В том же Google Cloud проекте создать OAuth client типа iOS с настоящим Bundle Identifier приложения. Android и web client ID не заменяют iOS client ID.
2. В DuelRush/Resources/SignIn.xcconfig задать GOOGLE_IOS_CLIENT_ID и GOOGLE_REVERSED_CLIENT_ID. Этот файл подключён к Debug и Release, а генератор проекта сохраняет значения. Пример: 123-abc.apps.googleusercontent.com и com.googleusercontent.apps.123-abc. Значения передаются в Info.plist автоматически.
3. GIDServerClientID уже указывает на публичный web client ID существующего Android API. При переносе на другой сервер менять его согласованно с GOOGLE_AUTH_WEB_CLIENT_ID сервера.
4. Запустить на Mac/iPhone и проверить вход существующим Google-пользователем Android, новый аккаунт, отмену системного окна, возврат в приложение и выход.

При удалённом или неправильном iOS client ID кнопка сообщает о незавершённой настройке; приложение не создаёт фиктивный аккаунт. Отменять Google-вход можно в системном окне. При выходе из DuelRush также очищается сеанс Google SDK.

Перед публикацией требуется выполнить пункт про альтернативу стороннему входу из APP_STORE_CHECKLIST.md (правило Apple 4.8), проверить раскрытие данных SDK и реальный сценарий на устройстве. Sign in with Apple теперь добавлен; его настройка описана в APPLE_SIGN_IN.md.

Официальные инструкции: https://developers.google.com/identity/sign-in/ios/start-integrating и https://developers.google.com/identity/sign-in/ios/sign-in.
