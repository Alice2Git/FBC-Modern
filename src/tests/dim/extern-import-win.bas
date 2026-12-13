' TEST_MODE : COMPILE_AND_RUN_OK

'' EXTERN ... IMPORT reads a variable from a DLL through its import pointer.  On
'' win64 the pointer was named _imp__X (the win32 spelling without the win32
'' underscore prefix), which no import library defines, so it did not link on
'' either backend; it is __imp_X there.

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

#if defined( __FB_WIN32__ )
	extern "C"
		extern import msvcrt_environ alias "_environ" as zstring ptr ptr
	end extern

	assert_( msvcrt_environ <> 0 )
	assert_( msvcrt_environ[0] <> 0 )
#endif
