package Pixels

import fmt "core:fmt"
import runtime "base:runtime"
import win32 "core:sys/windows"

main :: proc() {
    // Step 1: Get instance handle
    instance := win32.GetModuleHandleW(nil)
    
    // Step 2: Define and fill window class
    wc: win32.WNDCLASSW
    wc.lpfnWndProc = window_proc
    wc.hInstance = cast(win32.HINSTANCE)instance
    wc.lpszClassName = cast(cstring16)"PixelPainterWindowClass"
    wc.hCursor = win32.LoadCursorW(nil, transmute(win32.LPCWSTR)win32.IDC_ARROW)
    wc.hbrBackground = cast(win32.HBRUSH)cast(uintptr)(win32.COLOR_BACKGROUND + 1)  // Background color
    
    // Step 3: Register the window class
    win32.RegisterClassW(&wc)
    
    // Step 4: Create the window
    hwnd := win32.CreateWindowExW(
        0,                              // dwExStyle: Extended style (0 = none)
        "PixelPainterWindowClass",             // lpClassName: Class name (must match registered)
        "Pixel Painter",                // lpWindowName: Window title text
        win32.WS_OVERLAPPEDWINDOW,     // dwStyle: Window style flags
        win32.CW_USEDEFAULT,           // x: X position (CW_USEDEFAULT = let Windows decide)
        win32.CW_USEDEFAULT,           // y: Y position
        800,                           // nWidth: Window width in pixels
        600,                            // nHeight: Window height in pixels
        nil,                            // hWndParent: Parent window (nil = no parent)
        nil,                            // hMenu: Menu handle (nil = no menu)
        cast(win32.HINSTANCE)instance,                       // hInstance: Your app instance
        nil,                            // lpParam: Creation data (nil = none)
    )

    if hwnd == nil {
    // Window creation failed
    // In a real application, you might want to log why it failed
    // or display an error message
    fmt.println("Failed to create window!")
    return
    }

    // Step 5: Show the window
    win32.ShowWindow(hwnd, win32.SW_SHOW)
    win32.UpdateWindow(hwnd)
    
    // Step 6: Message loop
    msg: win32.MSG
    for cast(bool)win32.GetMessageW(&msg, nil, 0, 0) {
        win32.TranslateMessage(&msg)
        win32.DispatchMessageW(&msg)
    }
}

window_proc :: proc "stdcall" (
    hwnd: win32.HWND, 
    msg: win32.UINT, 
    wparam: win32.WPARAM, 
    lparam: win32.LPARAM
) -> win32.LRESULT {
    context = runtime.default_context()
    
    // Handle messages here
    switch msg {
    case win32.WM_PAINT:
        ps: win32.PAINTSTRUCT
        hdc := win32.BeginPaint(hwnd, &ps)  // Get device context
    
        // NOW you can draw!
        for y: i32 = 0; y < 200; y+=1 {
            for x: i32 = 0; x < 200; x+=1 {
                color := win32.RGB(cast(byte)(x * 256 / 200), cast(byte)(y * 256 / 200), 128)
                win32.SetPixel(hdc, x, y, color)
            }
        }    
        win32.EndPaint(hwnd, &ps)  // Release device context
        return 0
    case win32.WM_DESTROY:
        win32.PostQuitMessage(0)
        return 0
    }
    
    return win32.DefWindowProcW(hwnd, msg, wparam, lparam)
}
