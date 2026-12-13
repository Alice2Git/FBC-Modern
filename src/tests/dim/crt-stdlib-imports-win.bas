' TEST_MODE : COMPILE_AND_RUN_OK

'' The variables crt/win32/stdlib.bi imports from msvcrt link and hold sane
'' values.  They used to be declared as _argc / _argv / __mbcur_max /
'' sys_errlist, names msvcrt does not export, and as pointers instead of ints.

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

#if defined( __FB_WIN32__ )
	#include "crt/stdlib.bi"
	#include "crt/string.bi"

	assert_( __argc >= 1 )
	assert_( *__argv[0] <> "" )
	assert_( __mb_cur_max >= 1 )
	assert_( _sys_nerr > 2 )
	assert_( *(@_sys_errlist)[2] = *strerror( 2 ) )
	assert_( _fmode >= 0 )
#endif
