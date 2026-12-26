'' str( wstring ) cu un caracter care nu există în codepage: '?' în locul lui
''
'' Înainte de 1.20.16 lungimea ieșea -1, iar programul cădea.

#include "fbcunit.bi"

SUITE( fbc_tests.string_.str_unconvertible )

	'' U+2603 (om de zăpadă) nu e în niciun codepage pe un octet
	#define UNCONVERTIBLE wchr( 97, &h2603, 98 )

	TEST( str_ )
		dim as wstring * 10 w = UNCONVERTIBLE
		CU_ASSERT_EQUAL( len( str( w ) ), 3 )
		CU_ASSERT_EQUAL( str( w ), "a?b" )
		dim as string s = str( w ) + "c"
		CU_ASSERT_EQUAL( s, "a?bc" )
	END_TEST

	TEST( zstring_ )
		dim as wstring * 10 w = UNCONVERTIBLE
		dim as zstring * 10 z = str( w )
		CU_ASSERT_EQUAL( z, "a?b" )
	END_TEST

	#ifdef __FB_WIN32__
	TEST( surrogates )
		dim as wstring * 10 w = wchr( &hD83D, &hDE00 ) + "x"
		CU_ASSERT_EQUAL( str( w ), "?x" )
		'' jumătate de pereche, la sfârșit
		w = "x" + wchr( &hD83D )
		CU_ASSERT_EQUAL( str( w ), "x?" )
	END_TEST
	#endif

	TEST( long_ )
		dim as wstring * 5001 w = wstring( 5000, &h2603 )
		CU_ASSERT_EQUAL( str( w ), string( 5000, "?" ) )
	END_TEST

END_SUITE
