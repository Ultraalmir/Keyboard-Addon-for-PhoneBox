#include <windows.h>
#include <shlobj.h>
#include <strsafe.h>

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE previous, PWSTR args, int show)
{
    const wchar_t *caption = L"PhoneBox Keyboard Add-on";
    wchar_t directory[32768], executable[32768];
    PWSTR local = NULL;
    if (FAILED(SHGetKnownFolderPath(&FOLDERID_LocalAppData, 0, NULL, &local)))
        goto error;
    HRESULT result = StringCchPrintfW(directory, ARRAYSIZE(directory),
        L"%ls\\Programs\\PhoneBoxKeyboardAddon", local);
    CoTaskMemFree(local);
    if (FAILED(result) || FAILED(StringCchPrintfW(executable, ARRAYSIZE(executable),
        L"%ls\\PhoneBoxKeyboardAddon.exe", directory)))
        goto error;
    if (GetFileAttributesW(executable) == INVALID_FILE_ATTRIBUTES) {
        MessageBoxW(NULL, L"Extraia o pacote oficial e execute install.ps1 antes de abrir as configurações.",
                    caption, MB_OK | MB_ICONINFORMATION);
        return 3;
    }
    if ((INT_PTR)ShellExecuteW(NULL, L"open", executable, L"--settings", directory, SW_SHOWNORMAL) > 32)
        return 0;
error:
    MessageBoxW(NULL, L"Não foi possível abrir as configurações do complemento.",
                caption, MB_OK | MB_ICONERROR);
    return 4;
}
