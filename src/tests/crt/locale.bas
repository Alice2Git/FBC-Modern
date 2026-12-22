#include once "fbcunit.bi"
#include once "crt/locale.bi"
#include once "crt/stddef.bi"

'' crt/locale.bi used the glibc category values on every target, so on
'' Windows setlocale(LC_CTYPE, ...) changed LC_ALL (glibc LC_CTYPE = 0 is
'' the Windows LC_ALL), and struct lconv had six int_* fields the Windows
'' CRT does not have.

SUITE( fbc_tests.crt.locale_ )

	'' A locale whose decimal point is not '.', to see that LC_NUMERIC
	'' survives a change of LC_CTYPE.  Empty if none is installed.
	private function setCommaNumeric( ) as string
		static names(0 to 4) as zstring * 32 = _
			{ "German_Germany.1252", "de-DE", "de_DE.UTF-8", "de_DE.utf8", "de_DE" }
		for i as integer = lbound( names ) to ubound( names )
			if( setlocale( LC_NUMERIC, names(i) ) <> NULL ) then
				if( *localeconv( )->decimal_point = "," ) then
					return *setlocale( LC_NUMERIC, NULL )
				end if
			end if
		next
		setlocale( LC_NUMERIC, "C" )
		return ""
	end function

	TEST( category_values )
		#ifdef __FB_WIN32__
			CU_ASSERT_EQUAL( LC_ALL, 0 )
			CU_ASSERT_EQUAL( LC_COLLATE, 1 )
			CU_ASSERT_EQUAL( LC_CTYPE, 2 )
			CU_ASSERT_EQUAL( LC_MONETARY, 3 )
			CU_ASSERT_EQUAL( LC_NUMERIC, 4 )
			CU_ASSERT_EQUAL( LC_TIME, 5 )
			CU_ASSERT_EQUAL( LC_MIN, LC_ALL )
			CU_ASSERT_EQUAL( LC_MAX, LC_TIME )
			#ifdef LC_MESSAGES
				CU_FAIL( "LC_MESSAGES does not exist in the Windows CRT" )
			#endif
		#elseif defined( __FB_LINUX__ )
			CU_ASSERT_EQUAL( LC_CTYPE, 0 )
			CU_ASSERT_EQUAL( LC_NUMERIC, 1 )
			CU_ASSERT_EQUAL( LC_ALL, 6 )
			CU_ASSERT_EQUAL( LC_MESSAGES, 5 )
		#endif
	END_TEST

	TEST( lconv_layout )
		'' The Windows lconv ends at n_sign_posn.
		#ifdef __FB_WIN32__
			CU_ASSERT_EQUAL( offsetof( lconv, n_sign_posn ), 10 * sizeof( any ptr ) + 7 )
			CU_ASSERT_EQUAL( sizeof( lconv ), 10 * sizeof( any ptr ) + 8 )
		#else
			CU_ASSERT_EQUAL( offsetof( lconv, int_n_sign_posn ), 10 * sizeof( any ptr ) + 13 )
		#endif
	END_TEST

	TEST( ctype_leaves_other_categories )
		dim saved as string = *setlocale( LC_ALL, NULL )

		setlocale( LC_ALL, "C" )
		dim numeric as string = setCommaNumeric( )
		#ifdef __FB_WIN32__
			'' Windows always has the German locale, so the check below
			'' must not be skipped there.
			CU_ASSERT( len( numeric ) > 0 )
		#endif
		if( len( numeric ) > 0 ) then
			setlocale( LC_COLLATE, numeric )
		end if
		dim collate as string = *setlocale( LC_COLLATE, NULL )

		'' Change only LC_CTYPE.
		CU_ASSERT( setlocale( LC_CTYPE, "C" ) <> NULL )
		CU_ASSERT_EQUAL( *setlocale( LC_CTYPE, NULL ), "C" )
		CU_ASSERT_EQUAL( *setlocale( LC_COLLATE, NULL ), collate )
		if( len( numeric ) > 0 ) then
			CU_ASSERT_EQUAL( *setlocale( LC_NUMERIC, NULL ), numeric )
			CU_ASSERT_EQUAL( *localeconv( )->decimal_point, "," )
		else
			CU_ASSERT_EQUAL( *setlocale( LC_NUMERIC, NULL ), "C" )
		end if

		'' The round trip restores everything.
		setlocale( LC_ALL, saved )
		CU_ASSERT_EQUAL( *setlocale( LC_ALL, NULL ), saved )
	END_TEST

END_SUITE
