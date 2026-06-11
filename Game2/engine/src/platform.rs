//! The hand-rolled wasm ABI. `register_app!(GameType)` generates the
//! `extern "C"` exports the JS host calls. The module ends up with ZERO
//! imports, which is why plain Node can drive it headlessly in tests.
//!
//! Host protocol per frame:
//!   1. (events) vg_key / vg_char as they happen
//!   2. n = vg_frame(dt, w, h, year, month, day, hour, min, sec, weekday)
//!   3. replay n commands from vg_cmds() (+ text bytes from vg_text_*)
//!   4. play vg_sfx_len() ids from vg_sfx_ptr()
//!   5. if vg_save_len() > 0, persist vg_save_ptr() bytes to localStorage
//!
//! Boot: ptr = vg_alloc(len); write save bytes; vg_init(seed_lo, seed_hi, len)

use core::cell::UnsafeCell;

/// Single-threaded wasm singleton slot. wasm32-unknown-unknown has no
/// threads, so the unsafe Sync is sound there; native tests construct
/// their app + Ctx directly and never touch this.
pub struct AppSlot<T> {
    cell: UnsafeCell<Option<T>>,
}

unsafe impl<T> Sync for AppSlot<T> {}

impl<T> AppSlot<T> {
    pub const fn new() -> AppSlot<T> {
        AppSlot {
            cell: UnsafeCell::new(None),
        }
    }

    #[allow(clippy::mut_from_ref)]
    pub fn get(&self) -> &mut Option<T> {
        unsafe { &mut *self.cell.get() }
    }
}

/// Byte arena the host writes into before vg_init (save payload).
pub struct Arena {
    cell: UnsafeCell<Vec<u8>>,
}

unsafe impl Sync for Arena {}

impl Arena {
    pub const fn new() -> Arena {
        Arena {
            cell: UnsafeCell::new(Vec::new()),
        }
    }

    pub fn alloc(&self, len: usize) -> *mut u8 {
        let v = unsafe { &mut *self.cell.get() };
        v.clear();
        v.resize(len, 0);
        v.as_mut_ptr()
    }

    pub fn take_string(&self, len: usize) -> Option<String> {
        if len == 0 {
            return None;
        }
        let v = unsafe { &mut *self.cell.get() };
        if v.len() < len {
            return None;
        }
        String::from_utf8(v[..len].to_vec()).ok()
    }
}

#[macro_export]
macro_rules! register_app {
    ($t:ty) => {
        static __APP: $crate::platform::AppSlot<($t, $crate::Ctx)> =
            $crate::platform::AppSlot::new();
        static __ARENA: $crate::platform::Arena = $crate::platform::Arena::new();

        #[no_mangle]
        pub extern "C" fn vg_alloc(len: u32) -> *mut u8 {
            __ARENA.alloc(len as usize)
        }

        #[no_mangle]
        pub extern "C" fn vg_init(seed_lo: u32, seed_hi: u32, save_len: u32) {
            let mut ctx = $crate::Ctx::new();
            ctx.boot_seed = ((seed_hi as u64) << 32) | seed_lo as u64;
            ctx.loaded_save = __ARENA.take_string(save_len as usize);
            let app = <$t as $crate::App>::init(&mut ctx);
            *__APP.get() = Some((app, ctx));
        }

        #[no_mangle]
        pub extern "C" fn vg_key(code: u32, down: u32) {
            if let Some((_, ctx)) = __APP.get().as_mut() {
                ctx.input.key_event(code, down != 0);
            }
        }

        #[no_mangle]
        pub extern "C" fn vg_char(codepoint: u32) {
            if let Some((_, ctx)) = __APP.get().as_mut() {
                if let Some(c) = char::from_u32(codepoint) {
                    ctx.input.char_event(c);
                }
            }
        }

        #[no_mangle]
        #[allow(clippy::too_many_arguments)]
        pub extern "C" fn vg_frame(
            dt: f32,
            w: f32,
            h: f32,
            year: f32,
            month: f32,
            day: f32,
            hour: f32,
            minute: f32,
            second: f32,
            weekday: f32,
        ) -> u32 {
            let Some((app, ctx)) = __APP.get().as_mut() else {
                return 0;
            };
            ctx.dt_ms = dt.clamp(0.0, 100.0);
            ctx.width = w;
            ctx.height = h;
            ctx.clock = $crate::WallClock {
                year: year as i32,
                month: month as i32,
                day: day as i32,
                hour: hour as i32,
                minute: minute as i32,
                second: second as i32,
                weekday: weekday as i32,
            };
            ctx.draw.clear();
            ctx.sfx.clear();
            ctx.save_out = None;
            $crate::App::frame(app, ctx);
            ctx.input.end_frame();
            ctx.draw.len() as u32
        }

        #[no_mangle]
        pub extern "C" fn vg_cmds() -> *const f32 {
            match __APP.get().as_ref() {
                Some((_, ctx)) => ctx.draw.cmds.as_ptr(),
                None => core::ptr::null(),
            }
        }

        #[no_mangle]
        pub extern "C" fn vg_text_ptr() -> *const u8 {
            match __APP.get().as_ref() {
                Some((_, ctx)) => ctx.draw.text.as_ptr(),
                None => core::ptr::null(),
            }
        }

        #[no_mangle]
        pub extern "C" fn vg_text_len() -> u32 {
            match __APP.get().as_ref() {
                Some((_, ctx)) => ctx.draw.text.len() as u32,
                None => 0,
            }
        }

        #[no_mangle]
        pub extern "C" fn vg_sfx_ptr() -> *const u32 {
            match __APP.get().as_ref() {
                Some((_, ctx)) => ctx.sfx.as_ptr() as *const u32,
                None => core::ptr::null(),
            }
        }

        #[no_mangle]
        pub extern "C" fn vg_sfx_len() -> u32 {
            match __APP.get().as_ref() {
                Some((_, ctx)) => ctx.sfx.len() as u32,
                None => 0,
            }
        }

        #[no_mangle]
        pub extern "C" fn vg_save_ptr() -> *const u8 {
            match __APP.get().as_ref() {
                Some((_, ctx)) => match &ctx.save_out {
                    Some(s) => s.as_ptr(),
                    None => core::ptr::null(),
                },
                None => core::ptr::null(),
            }
        }

        #[no_mangle]
        pub extern "C" fn vg_save_len() -> u32 {
            match __APP.get().as_ref() {
                Some((_, ctx)) => ctx.save_out.as_ref().map(|s| s.len()).unwrap_or(0) as u32,
                None => 0,
            }
        }
    };
}
