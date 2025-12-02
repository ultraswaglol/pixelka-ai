import os
import sys

# Имя файла с переменными
ENV_FILE = ".env"

# Переменные, которые НЕ НУЖНО включать в веб-сборку
BLACKLIST = [
    "N8N_API_TOKEN", 
]

def main():
    if not os.path.exists(ENV_FILE):
        print(f"Error: {ENV_FILE} not found!")
        return

    dart_defines = []
    
    print(f"--- Reading {ENV_FILE} ---")
    
    try:
        with open(ENV_FILE, "r", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                
                if "=" in line:
                    key, value = line.split("=", 1)
                    key = key.strip()
                    value = value.strip().strip('"').strip("'")
                    
                    if key in BLACKLIST:
                        print(f"🙈 Skipping sensitive key: {key}")
                        continue
                    
                    dart_defines.append(f'--dart-define={key}={value}')
                    print(f"✅ Added: {key}")
    except Exception as e:
        print(f"Error reading file: {e}")
        return

    # ИСПРАВЛЕНИЕ: Убрали флаг --web-renderer html
    command = f"flutter build web --release {' '.join(dart_defines)}"
    
    print("\n🚀 Starting Build Process...")
    print(f"Command: {command}\n")
    
    os.system(command)

if __name__ == "__main__":
    main()