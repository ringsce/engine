#include <windows.h>
#include <stdio.h>

int main(void)
{
    printf("Hello from LLVM-Mingw (Windows ARM64)!\n");
    MessageBoxA(
        NULL,
        "Hello from LLVM-Mingw!",
        "Windows ARM64",
        MB_OK | MB_ICONINFORMATION
    );
    return 0;
}

