#include "fbcunit.bi"

'' The threaded runtime must not disturb the Win32 last error code.
''
'' With -mt the runtime reads its per-thread data with TlsGetValue(), which sets
'' the last error to 0 when it succeeds. Any runtime call between a failed API
'' call and GetLastError() / WSAGetLastError() therefore lost the error code:
'' with -exx even leaving a FB procedure did it (fb_ErrorSetFuncName), so a thin
'' wrapper around an API call always reported error 0. Without -exx, a string
'' temporary was enough.

#ifdef __FB_WIN32__

SUITE( fbc_tests.threads.last_error )

	extern "Windows"
		declare sub SetLastError_ alias "SetLastError" ( byval e as ulong )
		declare function GetLastError_ alias "GetLastError" ( ) as ulong
	end extern

	const ERR_TEST = 10061

	function FailingCall( ) as long
		SetLastError_( ERR_TEST )
		return -1
	end function

	function ReadLastError( ) as ulong
		return GetLastError_( )
	end function

	'' leaving and entering a FB procedure (matters with -exx)
	TEST( procedures )
		for i as integer = 1 to 3
			dim as long r = FailingCall( )
			dim as ulong e = GetLastError_( )
			CU_ASSERT_EQUAL( r, -1 )
			CU_ASSERT_EQUAL( e, ERR_TEST )

			SetLastError_( ERR_TEST + i )
			e = ReadLastError( )
			CU_ASSERT_EQUAL( e, ERR_TEST + i )
		next
	END_TEST

	'' string temporaries (matter without -exx too)
	TEST( strings )
		dim as string s = "abcdef", t
		dim as ustring u = "abcdef", v

		t = mid( s, 2, 3 ) & "x"
		v = mid( u, 2, 3 ) & "x"

		SetLastError_( ERR_TEST )
		t = mid( s, 2, 3 ) & "x"
		dim as ulong e = GetLastError_( )
		CU_ASSERT_EQUAL( e, ERR_TEST )
		CU_ASSERT_EQUAL( t, "bcdx" )

		SetLastError_( ERR_TEST )
		v = mid( u, 2, 3 ) & "x"
		e = GetLastError_( )
		CU_ASSERT_EQUAL( e, ERR_TEST )
		CU_ASSERT( v = "bcdx" )
	END_TEST

	'' a new thread, whose runtime data is created on first use
	dim shared as ulong threadErr1, threadErr2

	sub Worker( byval p as any ptr )
		dim as string s = "abcdef", t
		SetLastError_( ERR_TEST )
		t = mid( s, 2, 3 ) & "x"
		threadErr1 = GetLastError_( )
		dim as long r = FailingCall( )
		threadErr2 = GetLastError_( )
	end sub

	TEST( newThread )
		dim as any ptr th = threadcreate( @Worker, 0 )
		CU_ASSERT( th <> 0 )
		threadwait( th )
		CU_ASSERT_EQUAL( threadErr1, ERR_TEST )
		CU_ASSERT_EQUAL( threadErr2, ERR_TEST )
	END_TEST

END_SUITE

#endif
