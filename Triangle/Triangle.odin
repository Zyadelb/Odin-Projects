package Triangle

import fmt "core:fmt"
import runtime "base:runtime"
import win32 "core:sys/windows"
import "core:math"
import mem "core:mem"

TRANSPARENT :: 1

main_window_handle: win32.HWND

VirtualPixel :: struct {
    color: u32
}

Framebuffer :: struct {
    width, height: i32,
    pixels: []VirtualPixel
}

framebuffer: Framebuffer

Coordinates :: struct {
    x1, y1: f32,
    x2, y2: f32,
    x3, y3: f32,
}

Coords_i32 :: struct {
        x1, y1: i32,
        x2, y2: i32,
        x3, y3: i32,
}

user_coords: Coordinates
has_coords := false

// Dialog control IDs
IDC_EDIT_X1 :: 1001
IDC_EDIT_Y1 :: 1002
IDC_EDIT_X2 :: 1003
IDC_EDIT_Y2 :: 1004
IDC_EDIT_X3 :: 1005
IDC_EDIT_Y3 :: 1006
IDC_OK :: 1007
IDC_CANCEL :: 1008

main :: proc() {
    instance := win32.GetModuleHandleW(nil)
    
    // Register main window class
    wc: win32.WNDCLASSW
    wc.lpfnWndProc = window_proc
    wc.hInstance = cast(win32.HINSTANCE)instance
    wc.lpszClassName = cast(cstring16)"PixelPainterWindowClass"
    wc.hCursor = win32.LoadCursorW(nil, transmute(win32.LPCWSTR)win32.IDC_ARROW)
    wc.hbrBackground = cast(win32.HBRUSH)cast(uintptr)(win32.COLOR_BACKGROUND + 1)
    wc.style = win32.CS_HREDRAW | win32.CS_VREDRAW

    // Register coordinate input dialog class
    wc2: win32.WNDCLASSW
    wc2.lpfnWndProc = coords_window_proc
    wc2.hInstance = cast(win32.HINSTANCE)instance
    wc2.lpszClassName = cast(cstring16)"CoordsInputClass"
    wc2.hCursor = win32.LoadCursorW(nil, transmute(win32.LPCWSTR)win32.IDC_ARROW)
    wc2.hbrBackground = cast(win32.HBRUSH)cast(uintptr)(win32.COLOR_WINDOW+1)

    win32.RegisterClassW(&wc)
    win32.RegisterClassW(&wc2)
    
    main_window_handle = win32.CreateWindowExW(
        0,                              // dwExStyle: Extended style (0 = none)
        "PixelPainterWindowClass",      // lpClassName: Class name (must match registered)
        "Pixel Painter",                // lpWindowName: Window title text
        win32.WS_OVERLAPPEDWINDOW,      // dwStyle: Window style flags
        win32.CW_USEDEFAULT,            // x: X position (CW_USEDEFAULT = let Windows decide)
        win32.CW_USEDEFAULT,            // y: Y position
        800,                            // nWidth: Window width in pixels
        600,                            // nHeight: Window height in pixels
        nil,                            // hWndParent: Parent window (nil = no parent)
        nil,                            // hMenu: Menu handle (nil = no menu)
        cast(win32.HINSTANCE)instance,  // hInstance: Your app instance
        nil,                            // lpParam: Creation data (nil = none)
    )

    if main_window_handle == nil {
    // Better error handling could be added, but it is too much work to do with WindowsAPI
    fmt.println("Failed to create window!")
    return
    }
    
    win32.ShowWindow(main_window_handle, win32.SW_SHOW)
    win32.UpdateWindow(main_window_handle)
    
    // Message loop - basically the main loop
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
    
    // Handling the msg from the message loop
    switch msg {
        case win32.WM_KEYDOWN:
            // T key: Opens coordinate input dialog
            if wparam == 'T' {
                style := win32.WS_OVERLAPPEDWINDOW & ~win32.WS_THICKFRAME & ~win32.WS_MAXIMIZEBOX & ~win32.WS_MINIMIZEBOX
                style |= win32.WS_VISIBLE
                win32.CreateWindowExW(
                0,
                "CoordsInputClass",
                "Enter Coordinates",
                style,
                win32.CW_USEDEFAULT,
                win32.CW_USEDEFAULT,
                250,
                200,
                hwnd,
                nil,
                cast(win32.HINSTANCE)win32.GetModuleHandleW(nil),
                nil,
                )
            }

            // R key: Remove triangle
            if wparam == 'R' {
                has_coords = false
                win32.InvalidateRect(hwnd, nil, true)
                win32.UpdateWindow(hwnd)
            }

            return 0
        
        // What happens in the main screen
        case win32.WM_PAINT:
            ps: win32.PAINTSTRUCT
            hdc := win32.BeginPaint(hwnd, &ps)  // Get device context

            // Making screen reactive (for changes in screen size)
            rect: win32.RECT
            win32.GetClientRect(hwnd, &rect)
            width := rect.right
            height := rect.bottom

            // Initialize framebuffer
            framebuffer.width = width
            framebuffer.height = height
            framebuffer.pixels = make([]VirtualPixel, width * height)

            // Draw UI text (in a virtual framebuffer)
            text := "Press T to draw triangle"

            draw_text(20, 20, text, win32.RGB(255, 255, 255))

            text = "Press R to remove it"

            draw_text(20, 40, text, win32.RGB(255, 255, 255))

            // Draw coordinate grid
            draw_coordinates(hdc, width, height)

            // Draw triangle if coordinates have been entered
            if has_coords {
                draw_triangle(width, height)
            }

            // Render framebuffer to screen
            draw_framebuffer(hdc)

            delete(framebuffer.pixels)

            win32.EndPaint(hwnd, &ps)
            return 0
    
        case win32.WM_DESTROY:
            win32.PostQuitMessage(0)
            return 0
    }

    return win32.DefWindowProcW(hwnd, msg, wparam, lparam)
}

coords_window_proc :: proc "stdcall" (
    hwnd: win32.HWND,
    msg: win32.UINT,
    wparam: win32.WPARAM,
    lparam: win32.LPARAM
) -> win32.LRESULT {
    context = runtime.default_context()

    switch msg {
        case win32.WM_CTLCOLORSTATIC:
            hdc := cast(win32.HDC)wparam

            // Make background transparent for labels (statics)
            win32.SetBkMode(hdc, cast(win32.BKMODE)TRANSPARENT)
            return cast(win32.LRESULT)cast(uintptr)win32.GetStockObject(win32.NULL_BRUSH)

        case win32.WM_CREATE:
            // Create input fields for triangle vertices
            win32.CreateWindowExW(0, "STATIC", "X1:", win32.WS_VISIBLE|win32.WS_CHILD,
                10,10, 20,20, hwnd, nil, nil, nil)
            x1_edit := win32.CreateWindowExW(0, "EDIT", "", win32.WS_VISIBLE|win32.WS_CHILD|win32.WS_BORDER,
                40,10, 50,20, hwnd, cast(win32.HMENU)cast(uintptr)IDC_EDIT_X1, nil, nil)
                win32.SendMessageW(x1_edit, win32.EM_LIMITTEXT, 6, 0)
                win32.SetWindowTextW(x1_edit, cast(cstring16)"0.0")

            win32.CreateWindowExW(0, "STATIC", "Y1:", win32.WS_VISIBLE|win32.WS_CHILD,
                100,10, 20,20, hwnd, nil, nil, nil)
            y1_edit := win32.CreateWindowExW(0, "EDIT", "", win32.WS_VISIBLE|win32.WS_CHILD|win32.WS_BORDER,
                130,10, 50,20, hwnd, cast(win32.HMENU)cast(uintptr)IDC_EDIT_Y1, nil, nil)
                win32.SendMessageW(y1_edit, win32.EM_LIMITTEXT, 6, 0)
                win32.SetWindowTextW(y1_edit, cast(cstring16)"0.0")

            win32.CreateWindowExW(0, "STATIC", "X2:", win32.WS_VISIBLE|win32.WS_CHILD,
                10,40, 20,20, hwnd, nil, nil, nil)
            x2_edit := win32.CreateWindowExW(0, "EDIT", "", win32.WS_VISIBLE|win32.WS_CHILD|win32.WS_BORDER,
                40,40, 50,20, hwnd, cast(win32.HMENU)cast(uintptr)IDC_EDIT_X2, nil, nil)
                win32.SendMessageW(x2_edit, win32.EM_LIMITTEXT, 6, 0)
                win32.SetWindowTextW(x2_edit, cast(cstring16)"0.0")

            win32.CreateWindowExW(0, "STATIC", "Y2:", win32.WS_VISIBLE|win32.WS_CHILD,
                100,40, 20,20, hwnd, nil, nil, nil)
            y2_edit := win32.CreateWindowExW(0, "EDIT", "", win32.WS_VISIBLE|win32.WS_CHILD|win32.WS_BORDER,
                130,40, 50,20, hwnd, cast(win32.HMENU)cast(uintptr)IDC_EDIT_Y2, nil, nil)
                win32.SendMessageW(y2_edit, win32.EM_LIMITTEXT, 6, 0)
                win32.SetWindowTextW(y2_edit, cast(cstring16)"0.0")

            win32.CreateWindowExW(0, "STATIC", "X3:", win32.WS_VISIBLE|win32.WS_CHILD,
                10,70, 20,20, hwnd, nil, nil, nil)
            x3_edit := win32.CreateWindowExW(0, "EDIT", "", win32.WS_VISIBLE|win32.WS_CHILD|win32.WS_BORDER,
                40,70, 50,20, hwnd, cast(win32.HMENU)cast(uintptr)IDC_EDIT_X3, nil, nil)
                win32.SendMessageW(x3_edit, win32.EM_LIMITTEXT, 6, 0)
                win32.SetWindowTextW(x3_edit, cast(cstring16)"0.0")

            win32.CreateWindowExW(0, "STATIC", "Y3:", win32.WS_VISIBLE|win32.WS_CHILD,
                100,70, 20,20, hwnd, nil, nil, nil)
            y3_edit := win32.CreateWindowExW(0, "EDIT", "", win32.WS_VISIBLE|win32.WS_CHILD|win32.WS_BORDER,
                130,70, 50,20, hwnd, cast(win32.HMENU)cast(uintptr)IDC_EDIT_Y3, nil, nil)
                win32.SendMessageW(y3_edit, win32.EM_LIMITTEXT, 6, 0)
                win32.SetWindowTextW(y3_edit, cast(cstring16)"0.0")
            
            
            // OK Button
            win32.CreateWindowExW(0, "BUTTON", "OK", win32.WS_VISIBLE|win32.WS_CHILD,
                40,120, 60,25, hwnd, cast(win32.HMENU)cast(uintptr)IDC_OK, nil, nil)

            // Cancel Button
            win32.CreateWindowExW(0, "BUTTON", "Cancel", win32.WS_VISIBLE|win32.WS_CHILD,
                120,120, 60,25, hwnd, cast(win32.HMENU)cast(uintptr)IDC_CANCEL, nil, nil)

            return 0

        case win32.WM_COMMAND:
            id := cast(i32)wparam & 0xFFFF              // LOWORD = control ID
            notify := (cast(u32)wparam >> 16) & 0xFFFF  // HIWORD = notification code

            // Validate input as user types (clamp to -10 to 10 range)
            if notify == win32.EN_CHANGE {
                buf: [16]u16
                win32.GetWindowTextW(win32.GetDlgItem(hwnd, id), &buf[0], len(buf))

                ok: bool
                val := parse_wide_float(&buf[0], &ok)

                // Update the edit box if value is invalid
                if !ok {
                    ws := wide_string_from_defaults(val)
                    win32.SetWindowTextW(win32.GetDlgItem(hwnd, id), cstring16(&ws[0]))
                    win32.SendMessageW(win32.GetDlgItem(hwnd, id), win32.EM_SETSEL, 0, cast(win32.LPARAM)(-1))
                } else if val > 10 {
                    val = 10
                    ws := wide_string_from_defaults(val)
                    win32.SetWindowTextW(win32.GetDlgItem(hwnd, id), cstring16(&ws[0]))
                    win32.SendMessageW(win32.GetDlgItem(hwnd, id), win32.EM_SETSEL, 0, cast(win32.LPARAM)(-1))
                } else if val < -10 {
                    val = -10
                    ws := wide_string_from_defaults(val)
                    win32.SetWindowTextW(win32.GetDlgItem(hwnd, id), cstring16(&ws[0]))
                    win32.SendMessageW(win32.GetDlgItem(hwnd, id), win32.EM_SETSEL, 0, cast(win32.LPARAM)(-1))
                }
            }

            // OK button: Read coordinates and trigger redraw
            if id == IDC_OK && notify == win32.BN_CLICKED {
                buf: [16]u16

                win32.GetWindowTextW(win32.GetDlgItem(hwnd, IDC_EDIT_X1), &buf[0], len(buf))
                user_coords.x1 = parse_wide_float(&buf[0])
                win32.GetWindowTextW(win32.GetDlgItem(hwnd, IDC_EDIT_Y1), &buf[0], len(buf))
                user_coords.y1 = parse_wide_float(&buf[0])
                win32.GetWindowTextW(win32.GetDlgItem(hwnd, IDC_EDIT_X2), &buf[0], len(buf))
                user_coords.x2 = parse_wide_float(&buf[0])
                win32.GetWindowTextW(win32.GetDlgItem(hwnd, IDC_EDIT_Y2), &buf[0], len(buf))
                user_coords.y2 = parse_wide_float(&buf[0])
                win32.GetWindowTextW(win32.GetDlgItem(hwnd, IDC_EDIT_X3), &buf[0], len(buf))
                user_coords.x3 = parse_wide_float(&buf[0])
                win32.GetWindowTextW(win32.GetDlgItem(hwnd, IDC_EDIT_Y3), &buf[0], len(buf))
                user_coords.y3 = parse_wide_float(&buf[0])

                has_coords = true
                parent := main_window_handle             // gets the handle for the main window from global variable
                win32.DestroyWindow(hwnd)
                // Rebuild main window after OK is clicked and coord window is destroyed
                if parent != nil {
                    win32.InvalidateRect(parent, nil, true)
                    win32.UpdateWindow(parent)
                }
                return 0
            }

            // Cancel button: Close dialog without saving
            if id == IDC_CANCEL && notify == win32.BN_CLICKED {
                win32.DestroyWindow(hwnd)
                return 0
            }

        case win32.WM_DESTROY:
            return 0
    }

    return win32.DefWindowProcW(hwnd, msg, wparam, lparam)
}

// Parse a wide string (UTF-16) to float, handling negative numbers and decimals
parse_wide_float :: proc(pointer: ^u16, ok: ^bool = nil) -> f32 {
    p: ^u16 =  pointer

    // Skip leading whitespace
    for p^ == ' ' || p^ == '\t' {
        p = mem.ptr_offset(p, 1)
    }

    // Handle sign
    sign: f32 = 1.0
    if p^ == '-' {
        sign = -1.0
        p = mem.ptr_offset(p, 1)
    } else if p^ == '+' {
        p = mem.ptr_offset(p, 1)
    }

    // Entry of a sign is not considered invalid input
    if p^ == 0 {
        if ok != nil {
            ok^ = true
        }
        return 0.0
    }

    value: f32 = 0.0
    found_digit := false

    // Parse integer part
    for p^ >= '0' && p^ <= '9' {
        found_digit = true
        value = value * 10.0 + f32(p^ - '0')
        p = mem.ptr_offset(p, 1)
    }

    // Parse fractional part
    if p^ == '.' {
        p = mem.ptr_offset(p, 1)
        place: f32 = 0.1

        for p^ >= '0' && p^ <= '9' {
            found_digit = true
            value += f32(p^ - '0') * place
            place *= 0.1
            p = mem.ptr_offset(p, 1)
        }
    }

    // Constrain to decimal input only
    if p^ == 0 {
        if ok != nil {
            ok^ = found_digit
        }

        return value * sign
    } else {
        if ok != nil {
            ok^ = false
        }
        return 0
    }
}

// Convert a float to a wide string (UTF-16)
// Only integer part is needed for this program
wide_string_from_defaults :: proc(value: f32) -> [32]u16 {
    buf: [32]u16
    idx := 0

    v := cast(i32)value
    if v < 0 {
        buf[idx] = '-'
        idx += 1
        v = -v
    }

    // Convert to decimal as reversed ASCII first
    rev: [16]u16
    r := 0
    if v == 0 {
        rev[r] = '0'
        r += 1
    } else {
        for v > 0 {
            rev[r] = u16('0' + (v % 10))
            r += 1
            v /= 10
        }
    }

    // Reverse into final buffer
    for i := r-1; i >= 0; i -= 1 {
        buf[idx] = rev[i]
        idx += 1
    }

    buf[idx] = 0 // null-terminate
    return buf
}

// Draw coordinate axes and labels
draw_coordinates :: proc(hdc: win32.HDC, width: i32, height: i32) {
    // Draw horizontal axis
    for x: i32 = 0; x < width; x+=1 {
        SetVirtualPixel(x, height/2, win32.RGB(255, 255, 255))
    }

    // Draw vertical axis
    for y: i32 = 0; y < height; y+=1 {
        SetVirtualPixel(width/2, y, win32.RGB(255, 255, 255))
    }

    // Draw horizontal axis labels (-9 to 9, skipping -10, 0, 10)
    current_coord : f32 = -10

    for x: f32 = 0; x < cast(f32)width; x+= (cast(f32)width)/20.0 {
        if current_coord == -10 || current_coord == 0 || current_coord == 10 {
            current_coord += 1
            continue
        }
        
        i32_x := cast(i32)x
        text := fmt.tprintf("%i", cast(i8)current_coord)

        // Draw tick marks
        SetVirtualPixel(i32_x, (height/2) - 1, win32.RGB(255, 255, 255))
        SetVirtualPixel(i32_x, (height/2) + 1, win32.RGB(255, 255, 255))

        // Draw labels
        if current_coord > 0 {
            draw_text(i32_x - 2, (height/2) + 7, text, win32.RGB(255, 255, 255))
        } else {
            draw_text(i32_x - 5, (height/2) + 7, text, win32.RGB(255, 255, 255))
        }
        current_coord += 1
    }
    
    // Same but for vertical axis
    current_coord = 10

    for y: f32 = 0; y < cast(f32)height; y+= (cast(f32)height)/20.0 {
        if current_coord == -10 || current_coord == 0 || current_coord == 10  {
            current_coord -= 1
            continue
        }
        
        i32_y := cast(i32)y
        text := fmt.tprintf("%i", cast(i8)current_coord)

        SetVirtualPixel((width/2) - 1, i32_y, win32.RGB(255, 255, 255))
        SetVirtualPixel((width/2) + 1, i32_y, win32.RGB(255, 255, 255))

        if current_coord > 0 {
            draw_text((width/2) + 8, i32_y - 3, text, win32.RGB(255, 255, 255))
        } else {
            draw_text((width/2) + 8, i32_y - 3, text, win32.RGB(255, 255, 255))
        }
        current_coord -= 1
    }
}

// Draw a filled triangle with color interpolation based on distance from vertices
draw_triangle :: proc(width: i32, height: i32) {
    // Scale user coordinates (-10 to 10) to screen space
    scale_x := (cast(f32)width)/20.0
    scale_y := (cast(f32)height)/20.0

    true_coordinates := Coords_i32 {
        x1 = cast(i32)(user_coords.x1 * scale_x),
        y1 = cast(i32)(user_coords.y1 * scale_y),
        x2 = cast(i32)(user_coords.x2 * scale_x),
        y2 = cast(i32)(user_coords.y2 * scale_y),
        x3 = cast(i32)(user_coords.x3 * scale_x),
        y3 = cast(i32)(user_coords.y3 * scale_y),
    }

    // Define line equations (Ax + By + C = 0) for each edge
    line :: struct {
        A: i32,
        B: i32,
        C: i32,
    }

    line1_2 := line {
        A = true_coordinates.y1 - true_coordinates.y2,
        B = true_coordinates.x2 - true_coordinates.x1,
        C = true_coordinates.x1*true_coordinates.y2 - true_coordinates.x2*true_coordinates.y1,
    }

    line1_3 := line {
        A = true_coordinates.y1 - true_coordinates.y3,
        B = true_coordinates.x3 - true_coordinates.x1,
        C = true_coordinates.x1*true_coordinates.y3 - true_coordinates.x3*true_coordinates.y1,
    }

    line2_3 := line {
        A = true_coordinates.y2 - true_coordinates.y3,
        B = true_coordinates.x3 - true_coordinates.x2,
        C = true_coordinates.x2*true_coordinates.y3 - true_coordinates.x3*true_coordinates.y2,
    }

    // Scan bounding box of triangle
    for y := min(true_coordinates.y1, true_coordinates.y2, true_coordinates.y3); y <= max(true_coordinates.y1, true_coordinates.y2, true_coordinates.y3); y += 1 {
        for x := min(true_coordinates.x1, true_coordinates.x2, true_coordinates.x3); x <= max(true_coordinates.x1, true_coordinates.x2, true_coordinates.x3); x += 1 {

            // Check if point is in region between edges 1-2 and 1-3
            if y >= min(true_coordinates.y1,true_coordinates.y2) && y <= max(true_coordinates.y1,true_coordinates.y2) && y >= min(true_coordinates.y1, true_coordinates.y3) && y <= max(true_coordinates.y1, true_coordinates.y3) {
                // Handle horizontal edges (A = 0)
                if line1_2.A == 0 {
                    if (line1_2.A * x + line1_2.B * y + line1_2.C == 0 && x > min(true_coordinates.x1, true_coordinates.x2) && x < max (true_coordinates.x1, true_coordinates.x2)) {
                        SetColor(width, height, x, y, true_coordinates)
                    }
                    continue
                }
                if line1_3.A == 0 {
                    if (line1_3.A * x + line1_3.B * y + line1_3.C == 0 && x > min(true_coordinates.x1, true_coordinates.x3) && x < max (true_coordinates.x1, true_coordinates.x3)) {
                        SetColor(width, height, x, y, true_coordinates)
                    }
                    continue
                }
                // Fill pixels between the two edges horizontally
                if x >= min((-line1_2.B * y - line1_2.C) / line1_2.A, (-line1_3.B * y - line1_3.C) / line1_3.A) && x <= max((-line1_2.B * y - line1_2.C) / line1_2.A, (-line1_3.B * y - line1_3.C) / line1_3.A) {
                    SetColor(width, height, x, y, true_coordinates)
                }
            }

            // Same but for the other two sets of edges
            if y >= min(true_coordinates.y1,true_coordinates.y2) && y <= max(true_coordinates.y1,true_coordinates.y2) && y >= min(true_coordinates.y2, true_coordinates.y3) && y <= max(true_coordinates.y2, true_coordinates.y3) {
                if line1_2.A == 0 {
                    if (line1_2.A * x + line1_2.B * y + line1_2.C == 0  && x > min(true_coordinates.x1, true_coordinates.x2) && x < max (true_coordinates.x1, true_coordinates.x2)) {
                        SetColor(width, height, x, y, true_coordinates)
                    }
                    continue
                }
                if line2_3.A == 0 {
                    if (line2_3.A * x + line2_3.B * y + line2_3.C == 0  && x > min(true_coordinates.x2, true_coordinates.x3) && x < max (true_coordinates.x2, true_coordinates.x3)) {
                        SetColor(width, height, x, y, true_coordinates)
                    }
                    continue
                }
                if x >= min((-line1_2.B * y - line1_2.C) / line1_2.A, (-line2_3.B * y - line2_3.C) / line2_3.A) && x <= max((-line1_2.B * y - line1_2.C) / line1_2.A, (-line2_3.B * y - line2_3.C) / line2_3.A) {
                    SetColor(width, height, x, y, true_coordinates)
                }
            }

            if y >= min(true_coordinates.y1,true_coordinates.y3) && y <= max(true_coordinates.y1,true_coordinates.y3) && y >= min(true_coordinates.y2, true_coordinates.y3) && y <= max(true_coordinates.y2, true_coordinates.y3) {
                if line1_3.A == 0 {
                    if (line1_3.A * x + line1_3.B * y + line1_3.C == 0  && x > min(true_coordinates.x1, true_coordinates.x3) && x < max (true_coordinates.x1, true_coordinates.x3)) {
                        SetColor(width, height, x, y, true_coordinates)
                    }
                    continue
                }
                if line2_3.A == 0 {
                    if (line2_3.A * x + line2_3.B * y + line2_3.C == 0  && x > min(true_coordinates.x2, true_coordinates.x3) && x < max (true_coordinates.x2, true_coordinates.x3)) {
                        SetColor(width, height, x, y, true_coordinates)
                    }
                    continue
                }
                if x >= min((-line1_3.B * y - line1_3.C) / line1_3.A, (-line2_3.B * y - line2_3.C) / line2_3.A) && x <= max((-line1_3.B * y - line1_3.C) / line1_3.A, (-line2_3.B * y - line2_3.C) / line2_3.A) {
                    SetColor(width, height, x, y, true_coordinates)
                }
            }
        }
    }
}

// Calculate pixel color using inverse distance weighting from vertices
// Vertex 1 = Blue, Vertex 2 = Green, Vertex 3 = Red
SetColor :: proc(width: i32, height: i32, x: i32, y: i32, true_coordinates: Coords_i32) {
    // Calculate Euclidean distance to each vertex
    dist_blue := math.sqrt_f32(cast(f32)((x-true_coordinates.x1)*(x-true_coordinates.x1)+(y-true_coordinates.y1)*(y-true_coordinates.y1)))
    dist_green := math.sqrt_f32(cast(f32)((x-true_coordinates.x2)*(x-true_coordinates.x2)+(y-true_coordinates.y2)*(y-true_coordinates.y2)))
    dist_red := math.sqrt_f32(cast(f32)((x-true_coordinates.x3)*(x-true_coordinates.x3)+(y-true_coordinates.y3)*(y-true_coordinates.y3)))

    // Handling zero and almost zero values for zero division
    epsilon :: 0.001

    if dist_blue < epsilon {
        SetVirtualPixel(x + width/2, height/2 - y, win32.RGB(255, 0, 0))
        return
    }
    if dist_green < epsilon {
        SetVirtualPixel(x + width/2, height/2 - y, win32.RGB(0, 255, 0))
        return
    }
    if dist_red < epsilon {
        SetVirtualPixel(x + width/2, height/2 - y, win32.RGB(0, 0, 255))
        return
    }

    // Inverse distance weighting
    weight_blue := 1 / dist_blue
    weight_green := 1 / dist_green
    weight_red := 1 / dist_red

    // Normalize weights so they sum to 1
    total_weight := weight_red + weight_green + weight_blue
    
    blue_ratio := weight_blue / total_weight
    green_ratio := weight_green / total_weight
    red_ratio := weight_red / total_weight

    // Set the actual color for the selected value
    SetVirtualPixel(x + width/2, height/2 - y, win32.RGB(cast(i32)(blue_ratio * 255), cast(i32)(green_ratio * 255), cast(i32)(red_ratio * 255)))
}

// Draw the pixel into the framebuffer
SetVirtualPixel :: proc(x, y: i32, color: u32) {
    if x < 0 || x >= framebuffer.width || y < 0 || y >= framebuffer.height {
        return
    }
    framebuffer.pixels[y * framebuffer.width + x].color = color
}

// Draw the full framebuffer to screen
draw_framebuffer :: proc(hdc: win32.HDC) {
    info: win32.BITMAPINFO
    info.bmiHeader.biSize = size_of(win32.BITMAPINFOHEADER)
    info.bmiHeader.biWidth = framebuffer.width
    info.bmiHeader.biHeight = -framebuffer.height // negative for top-down
    info.bmiHeader.biPlanes = 1
    info.bmiHeader.biBitCount = 32
    info.bmiHeader.biCompression = win32.BI_RGB

    win32.StretchDIBits(
        hdc,
        0, 0, framebuffer.width, framebuffer.height,
        0, 0, framebuffer.width, framebuffer.height,
        &framebuffer.pixels[0],
        &info,
        win32.DIB_RGB_COLORS,
        win32.SRCCOPY,
    )
}

// Parse the text into chars each with its own box
draw_text :: proc(x, y: i32, text: string, color: u32) {
    for i in 0..<cast(i32)len(text) {
        draw_char(x + i * 8, y, text[i], color)
    }
}

// Draw the char with the selected font
draw_char :: proc(x, y: i32, ch: u8, color: u32) {
    for row: i32 = 0; row < 8; row += 1 {
        line := font8x8_basic[ch][row]
        for col: u8 = 0; col < 8; col += 1 {
            if (line >> col) & 1 == 1 {
                SetVirtualPixel(x + cast(i32)col, y + row, color)
            }
        }
    }
}

// Constant: font8x8_basic
// Contains an 8x8 font map for unicode points U+0000 - U+007F (basic latin)
font8x8_basic : [128][8]u8 = {
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0000 (nul)
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0001
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0002
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0003
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0004
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0005
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0006
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0007
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0008
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0009
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+000A
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+000B
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+000C
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+000D
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+000E
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+000F
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0010
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0011
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0012
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0013
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0014
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0015
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0016
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0017
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0018
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0019
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+001A
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+001B
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+001C
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+001D
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+001E
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+001F
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0020 (space)
    { 0x18, 0x3C, 0x3C, 0x18, 0x18, 0x00, 0x18, 0x00},   // U+0021 (!)
    { 0x36, 0x36, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0022 (")
    { 0x36, 0x36, 0x7F, 0x36, 0x7F, 0x36, 0x36, 0x00},   // U+0023 (#)
    { 0x0C, 0x3E, 0x03, 0x1E, 0x30, 0x1F, 0x0C, 0x00},   // U+0024 ($)
    { 0x00, 0x63, 0x33, 0x18, 0x0C, 0x66, 0x63, 0x00},   // U+0025 (%)
    { 0x1C, 0x36, 0x1C, 0x6E, 0x3B, 0x33, 0x6E, 0x00},   // U+0026 (&)
    { 0x06, 0x06, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0027 (')
    { 0x18, 0x0C, 0x06, 0x06, 0x06, 0x0C, 0x18, 0x00},   // U+0028 (()
    { 0x06, 0x0C, 0x18, 0x18, 0x18, 0x0C, 0x06, 0x00},   // U+0029 ())
    { 0x00, 0x66, 0x3C, 0xFF, 0x3C, 0x66, 0x00, 0x00},   // U+002A (*)
    { 0x00, 0x0C, 0x0C, 0x3F, 0x0C, 0x0C, 0x00, 0x00},   // U+002B (+)
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x0C, 0x0C, 0x06},   // U+002C (,)
    { 0x00, 0x00, 0x00, 0x3F, 0x00, 0x00, 0x00, 0x00},   // U+002D (-)
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x0C, 0x0C, 0x00},   // U+002E (.)
    { 0x60, 0x30, 0x18, 0x0C, 0x06, 0x03, 0x01, 0x00},   // U+002F (/)
    { 0x3E, 0x63, 0x73, 0x7B, 0x6F, 0x67, 0x3E, 0x00},   // U+0030 (0)
    { 0x0C, 0x0E, 0x0C, 0x0C, 0x0C, 0x0C, 0x3F, 0x00},   // U+0031 (1)
    { 0x1E, 0x33, 0x30, 0x1C, 0x06, 0x33, 0x3F, 0x00},   // U+0032 (2)
    { 0x1E, 0x33, 0x30, 0x1C, 0x30, 0x33, 0x1E, 0x00},   // U+0033 (3)
    { 0x38, 0x3C, 0x36, 0x33, 0x7F, 0x30, 0x78, 0x00},   // U+0034 (4)
    { 0x3F, 0x03, 0x1F, 0x30, 0x30, 0x33, 0x1E, 0x00},   // U+0035 (5)
    { 0x1C, 0x06, 0x03, 0x1F, 0x33, 0x33, 0x1E, 0x00},   // U+0036 (6)
    { 0x3F, 0x33, 0x30, 0x18, 0x0C, 0x0C, 0x0C, 0x00},   // U+0037 (7)
    { 0x1E, 0x33, 0x33, 0x1E, 0x33, 0x33, 0x1E, 0x00},   // U+0038 (8)
    { 0x1E, 0x33, 0x33, 0x3E, 0x30, 0x18, 0x0E, 0x00},   // U+0039 (9)
    { 0x00, 0x0C, 0x0C, 0x00, 0x00, 0x0C, 0x0C, 0x00},   // U+003A (:)
    { 0x00, 0x0C, 0x0C, 0x00, 0x00, 0x0C, 0x0C, 0x06},   // U+003B (;)
    { 0x18, 0x0C, 0x06, 0x03, 0x06, 0x0C, 0x18, 0x00},   // U+003C (<)
    { 0x00, 0x00, 0x3F, 0x00, 0x00, 0x3F, 0x00, 0x00},   // U+003D (=)
    { 0x06, 0x0C, 0x18, 0x30, 0x18, 0x0C, 0x06, 0x00},   // U+003E (>)
    { 0x1E, 0x33, 0x30, 0x18, 0x0C, 0x00, 0x0C, 0x00},   // U+003F (?)
    { 0x3E, 0x63, 0x7B, 0x7B, 0x7B, 0x03, 0x1E, 0x00},   // U+0040 (@)
    { 0x0C, 0x1E, 0x33, 0x33, 0x3F, 0x33, 0x33, 0x00},   // U+0041 (A)
    { 0x3F, 0x66, 0x66, 0x3E, 0x66, 0x66, 0x3F, 0x00},   // U+0042 (B)
    { 0x3C, 0x66, 0x03, 0x03, 0x03, 0x66, 0x3C, 0x00},   // U+0043 (C)
    { 0x1F, 0x36, 0x66, 0x66, 0x66, 0x36, 0x1F, 0x00},   // U+0044 (D)
    { 0x7F, 0x46, 0x16, 0x1E, 0x16, 0x46, 0x7F, 0x00},   // U+0045 (E)
    { 0x7F, 0x46, 0x16, 0x1E, 0x16, 0x06, 0x0F, 0x00},   // U+0046 (F)
    { 0x3C, 0x66, 0x03, 0x03, 0x73, 0x66, 0x7C, 0x00},   // U+0047 (G)
    { 0x33, 0x33, 0x33, 0x3F, 0x33, 0x33, 0x33, 0x00},   // U+0048 (H)
    { 0x1E, 0x0C, 0x0C, 0x0C, 0x0C, 0x0C, 0x1E, 0x00},   // U+0049 (I)
    { 0x78, 0x30, 0x30, 0x30, 0x33, 0x33, 0x1E, 0x00},   // U+004A (J)
    { 0x67, 0x66, 0x36, 0x1E, 0x36, 0x66, 0x67, 0x00},   // U+004B (K)
    { 0x0F, 0x06, 0x06, 0x06, 0x46, 0x66, 0x7F, 0x00},   // U+004C (L)
    { 0x63, 0x77, 0x7F, 0x7F, 0x6B, 0x63, 0x63, 0x00},   // U+004D (M)
    { 0x63, 0x67, 0x6F, 0x7B, 0x73, 0x63, 0x63, 0x00},   // U+004E (N)
    { 0x1C, 0x36, 0x63, 0x63, 0x63, 0x36, 0x1C, 0x00},   // U+004F (O)
    { 0x3F, 0x66, 0x66, 0x3E, 0x06, 0x06, 0x0F, 0x00},   // U+0050 (P)
    { 0x1E, 0x33, 0x33, 0x33, 0x3B, 0x1E, 0x38, 0x00},   // U+0051 (Q)
    { 0x3F, 0x66, 0x66, 0x3E, 0x36, 0x66, 0x67, 0x00},   // U+0052 (R)
    { 0x1E, 0x33, 0x07, 0x0E, 0x38, 0x33, 0x1E, 0x00},   // U+0053 (S)
    { 0x3F, 0x2D, 0x0C, 0x0C, 0x0C, 0x0C, 0x1E, 0x00},   // U+0054 (T)
    { 0x33, 0x33, 0x33, 0x33, 0x33, 0x33, 0x3F, 0x00},   // U+0055 (U)
    { 0x33, 0x33, 0x33, 0x33, 0x33, 0x1E, 0x0C, 0x00},   // U+0056 (V)
    { 0x63, 0x63, 0x63, 0x6B, 0x7F, 0x77, 0x63, 0x00},   // U+0057 (W)
    { 0x63, 0x63, 0x36, 0x1C, 0x1C, 0x36, 0x63, 0x00},   // U+0058 (X)
    { 0x33, 0x33, 0x33, 0x1E, 0x0C, 0x0C, 0x1E, 0x00},   // U+0059 (Y)
    { 0x7F, 0x63, 0x31, 0x18, 0x4C, 0x66, 0x7F, 0x00},   // U+005A (Z)
    { 0x1E, 0x06, 0x06, 0x06, 0x06, 0x06, 0x1E, 0x00},   // U+005B ([)
    { 0x03, 0x06, 0x0C, 0x18, 0x30, 0x60, 0x40, 0x00},   // U+005C (\)
    { 0x1E, 0x18, 0x18, 0x18, 0x18, 0x18, 0x1E, 0x00},   // U+005D (])
    { 0x08, 0x1C, 0x36, 0x63, 0x00, 0x00, 0x00, 0x00},   // U+005E (^)
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF},   // U+005F (_)
    { 0x0C, 0x0C, 0x18, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+0060 (`)
    { 0x00, 0x00, 0x1E, 0x30, 0x3E, 0x33, 0x6E, 0x00},   // U+0061 (a)
    { 0x07, 0x06, 0x06, 0x3E, 0x66, 0x66, 0x3B, 0x00},   // U+0062 (b)
    { 0x00, 0x00, 0x1E, 0x33, 0x03, 0x33, 0x1E, 0x00},   // U+0063 (c)
    { 0x38, 0x30, 0x30, 0x3e, 0x33, 0x33, 0x6E, 0x00},   // U+0064 (d)
    { 0x00, 0x00, 0x1E, 0x33, 0x3f, 0x03, 0x1E, 0x00},   // U+0065 (e)
    { 0x1C, 0x36, 0x06, 0x0f, 0x06, 0x06, 0x0F, 0x00},   // U+0066 (f)
    { 0x00, 0x00, 0x6E, 0x33, 0x33, 0x3E, 0x30, 0x1F},   // U+0067 (g)
    { 0x07, 0x06, 0x36, 0x6E, 0x66, 0x66, 0x67, 0x00},   // U+0068 (h)
    { 0x0C, 0x00, 0x0E, 0x0C, 0x0C, 0x0C, 0x1E, 0x00},   // U+0069 (i)
    { 0x30, 0x00, 0x30, 0x30, 0x30, 0x33, 0x33, 0x1E},   // U+006A (j)
    { 0x07, 0x06, 0x66, 0x36, 0x1E, 0x36, 0x67, 0x00},   // U+006B (k)
    { 0x0E, 0x0C, 0x0C, 0x0C, 0x0C, 0x0C, 0x1E, 0x00},   // U+006C (l)
    { 0x00, 0x00, 0x33, 0x7F, 0x7F, 0x6B, 0x63, 0x00},   // U+006D (m)
    { 0x00, 0x00, 0x1F, 0x33, 0x33, 0x33, 0x33, 0x00},   // U+006E (n)
    { 0x00, 0x00, 0x1E, 0x33, 0x33, 0x33, 0x1E, 0x00},   // U+006F (o)
    { 0x00, 0x00, 0x3B, 0x66, 0x66, 0x3E, 0x06, 0x0F},   // U+0070 (p)
    { 0x00, 0x00, 0x6E, 0x33, 0x33, 0x3E, 0x30, 0x78},   // U+0071 (q)
    { 0x00, 0x00, 0x3B, 0x6E, 0x66, 0x06, 0x0F, 0x00},   // U+0072 (r)
    { 0x00, 0x00, 0x3E, 0x03, 0x1E, 0x30, 0x1F, 0x00},   // U+0073 (s)
    { 0x08, 0x0C, 0x3E, 0x0C, 0x0C, 0x2C, 0x18, 0x00},   // U+0074 (t)
    { 0x00, 0x00, 0x33, 0x33, 0x33, 0x33, 0x6E, 0x00},   // U+0075 (u)
    { 0x00, 0x00, 0x33, 0x33, 0x33, 0x1E, 0x0C, 0x00},   // U+0076 (v)
    { 0x00, 0x00, 0x63, 0x6B, 0x7F, 0x7F, 0x36, 0x00},   // U+0077 (w)
    { 0x00, 0x00, 0x63, 0x36, 0x1C, 0x36, 0x63, 0x00},   // U+0078 (x)
    { 0x00, 0x00, 0x33, 0x33, 0x33, 0x3E, 0x30, 0x1F},   // U+0079 (y)
    { 0x00, 0x00, 0x3F, 0x19, 0x0C, 0x26, 0x3F, 0x00},   // U+007A (z)
    { 0x38, 0x0C, 0x0C, 0x07, 0x0C, 0x0C, 0x38, 0x00},   // U+007B ({)
    { 0x18, 0x18, 0x18, 0x00, 0x18, 0x18, 0x18, 0x00},   // U+007C (|)
    { 0x07, 0x0C, 0x0C, 0x38, 0x0C, 0x0C, 0x07, 0x00},   // U+007D (})
    { 0x6E, 0x3B, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},   // U+007E (~)
    { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00}    // U+007F
};
