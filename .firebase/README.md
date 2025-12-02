# Pixelka AI 🤖

![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart)
![License](https://img.shields.io/badge/License-MIT-green)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Web-lightgrey)

[ 🇬🇧 English ](#-english) | [ 🇷🇺 Русский ](#-russian)

---

<a name="english"></a>
## 🇬🇧 English

**Pixelka AI** is a powerful, cross-platform AI assistant built with Flutter. It combines natural language processing, image generation, and voice interaction into a single, user-friendly interface. The app utilizes **N8N** workflows as a backend to orchestrate various AI models.

### ✨ Key Features

*   **💬 Smart Chat:** Context-aware conversations with Markdown support (code blocks, formatting).
*   **🎙️ Voice Interaction:**
    *   **STT (Speech-to-Text):** Send messages by voice.
    *   **TTS (Text-to-Speech):** The bot can reply with voice audio.
*   **🖼️ Image Capabilities:**
    *   **Generation:** Create images from text prompts directly in the chat.
    *   **Vision:** Analyze uploaded photos and ask questions about them.
*   **💾 Local History:** All chats are stored locally using **Hive** for privacy and offline access.
*   **💰 Monetization & Subscriptions:**
    *   Integrated subscription system (Free, Basic, Pro).
    *   **Payment Gateway:** WebView integration for processing payments.
    *   **Rewarded Ads:** Watch ads (Yandex Mobile Ads) to earn extra request limits.
*   **🤝 Referral System:** Invite friends and earn bonuses.
*   **⚙️ Customization:** Dark/Light themes, language switching, and interface settings.

### 🛠️ Tech Stack

*   **Frontend:** Flutter (Mobile & Web support).
*   **State Management:** Provider.
*   **Local Database:** Hive (NoSQL).
*   **Networking:** HTTP, Dio (logic handled via N8N webhooks).
*   **Ads:** Yandex Mobile Ads (with platform-specific stubs).
*   **Analytics:** AppMetrica.

### 🚀 Getting Started

To run this project locally, follow these steps:

1.  **Clone the repository:**
    ```bash
    git clone https://github.com/ultraswaglol/pixelka-ai.git
    cd pixelka-ai
    ```

2.  **Install dependencies:**
    ```bash
    flutter pub get
    ```

3.  **Environment Setup:**
    Create a `.env` file in the root directory. You can use `.env.example` as a template. You need to provide your N8N webhook URLs and API keys.

    ```properties
    # .env content example
    N8N_CHAT_URL=https://your-n8n-instance.com/webhook/...
    APPMETRICA_API_KEY=your_key_here
    REWARDED_AD_UNIT_ID=your_ad_id
    # ... fill other keys from .env.example
    ```

4.  **Run the app:**
    ```bash
    flutter run
    ```

### 📥 Download

You can download the latest APK from the [Releases Page](https://github.com/ultraswaglol/pixelka-ai/releases).

---

<a name="russian"></a>
## 🇷🇺 Русский

**Pixelka AI** — это мощный кроссплатформенный AI-ассистент, написанный на Flutter. Приложение объединяет текстовый чат, генерацию изображений и голосовое управление в удобном интерфейсе. В качестве бэкенда используются сценарии **N8N**, что позволяет гибко управлять логикой нейросетей.

### ✨ Возможности

*   **💬 Умный чат:** Поддержка контекста диалога и Markdown (блоки кода, форматирование).
*   **🎙️ Голосовое управление:**
    *   **STT (Распознавание речи):** Отправка голосовых сообщений.
    *   **TTS (Озвучка):** Бот может отвечать голосом.
*   **🖼️ Работа с изображениями:**
    *   **Генерация:** Создание картинок по текстовому запросу прямо в чате.
    *   **Vision:** Анализ загруженных фото (можно спросить бота, что на фото).
*   **💾 Локальная история:** Все переписки хранятся на устройстве с помощью **Hive**.
*   **💰 Монетизация и Подписки:**
    *   Система тарифов (Free, Basic, Pro).
    *   **Платежи:** Интеграция оплаты через WebView.
    *   **Реклама:** Возможность получить дополнительные запросы за просмотр рекламы (Yandex Mobile Ads).
*   **🤝 Реферальная система:** Приглашение друзей и получение бонусов.
*   **⚙️ Настройки:** Темная/Светлая тема, смена языка, настройка стиля чата.

### 🛠️ Технологический стек

*   **Frontend:** Flutter (поддержка Android и Web).
*   **State Management:** Provider.
*   **Local Database:** Hive (быстрая NoSQL база).
*   **Networking:** HTTP (вся логика через вебхуки N8N).
*   **Ads:** Yandex Mobile Ads (реализованы стабы для Web-версии).
*   **Analytics:** AppMetrica.

### 🚀 Запуск проекта

Чтобы запустить проект локально:

1.  **Клонируйте репозиторий:**
    ```bash
    git clone https://github.com/ultraswaglol/pixelka-ai.git
    cd pixelka-ai
    ```

2.  **Установите зависимости:**
    ```bash
    flutter pub get
    ```

3.  **Настройка окружения:**
    Создайте файл `.env` в корне проекта. Используйте `.env.example` как шаблон. Вам необходимо указать URL-адреса ваших вебхуков N8N и ключи API.

    ```properties
    # Пример содержимого .env
    N8N_CHAT_URL=https://your-n8n-instance.com/webhook/...
    APPMETRICA_API_KEY=ваш_ключ
    REWARDED_AD_UNIT_ID=id_рекламного_блока
    # ... заполните остальные ключи из .env.example
    ```

4.  **Запустите приложение:**
    ```bash
    flutter run
    ```

### 📥 Скачать

Скачать последнюю версию APK можно на странице [Releases](https://github.com/ultraswaglol/pixelka-ai/releases).

---


Developed with ❤️ by [ultraswaglol](https://github.com/ultraswaglol)