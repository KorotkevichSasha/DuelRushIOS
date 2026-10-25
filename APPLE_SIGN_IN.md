# Вход через Apple

Добавлены системная кнопка продолжения с Apple, криптографический nonce и state, отправка identityToken в POST /auth/apple. Сервер проверяет RSA-подпись по публичным ключам Apple, issuer, audience (Bundle ID), срок действия, свежесть, nonce и подтверждение email. Redis запрещает повторный обмен одного токена. Apple subject хранится отдельно от Google subject.

Повторный вход определяется по Apple subject, поэтому отсутствие email/имени при следующих авторизациях поддерживается. Подтверждённая почта связывает существующий общий аккаунт и сохраняет прогресс. Если пользователь выбирает скрытый адрес Apple, новый адрес обычно отличается от Android-аккаунта: без отдельной привязки это будет другой аккаунт. Произвольный email или Apple user ID от клиента не используются для аутентификации.

## На Mac

1. Выбрать свой Apple Developer Team и зарегистрированный Bundle Identifier. В Apple Developer для этого App ID включить Sign in with Apple. В Xcode предусмотрен entitlement com.apple.developer.applesignin=Default.
2. В действующем API уже задано APPLE_SIGN_IN_CLIENT_ID=com.duelrush.app; при выборе другого Bundle Identifier изменить настройку сервера. Для нынешнего проекта это com.duelrush.app, права на App ID нужно проверить в аккаунте Apple.
3. Собрать на Mac/iPhone; проверить первый вход с настоящей/скрытой почтой, повторный вход без имени и почты, отмену системного окна, совпадение существующей почты Android и выход.

Код и серверные проверки реализованы. Подпись приложения и реальный вход требуют Apple Developer Team и устройства/Simulator; на Windows они не выполнялись. Секретный Apple client key не нужен для проверки identityToken по публичным ключам. Обработка серверных уведомлений об отзыве Apple-входа и удаление Apple authorization через token revocation пока не реализованы; существующее удаление DuelRush-аккаунта удаляет локальную серверную запись.

Официальная документация: https://developer.apple.com/documentation/signinwithapple/verifying-a-user и https://developer.apple.com/documentation/authenticationservices/implementing-user-authentication-with-sign-in-with-apple.
