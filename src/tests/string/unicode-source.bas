'' Literale cu caractere din afara codepage-ului, într-un fișier UTF-8 cu BOM
''
'' Corpul unui generic, al unui lambda sau al unui STATIC FOR EACH e păstrat ca
'' text pe un octet; literalele trebuie să ajungă înapoi exact cum au fost scrise.
'' Înainte de 1.20.16 compilatorul cădea aici.

#include "fbcunit.bi"

#define LIT_PLAIN  "aș""b\n€😀"
#define LIT_ESC    !"aș\"b\n\\ț\u0219"
#define LIT_NOESC  $"\ș"

SUITE( fbc_tests.string_.unicode_source )

	#macro CHECK_LITERALS( )
		CU_ASSERT_EQUAL( asc( "ș" ), &h219 )
		CU_ASSERT_EQUAL( len( "ș" ), 1 )
		CU_ASSERT_EQUAL( sizeof( "ș" ), 2 * sizeof( wstring ) )
		CU_ASSERT( "aș""b\n€😀" = plain )
		CU_ASSERT( !"aș\"b\n\\ț\u0219" = esc )
		CU_ASSERT( $"\ș" = noesc )
	#endmacro

	dim shared as wstring * 20 plain, esc, noesc

	enum E
		one
		two
	end enum

	sub Gen( of T )( byval x as T )
		CHECK_LITERALS( )
	end sub

	SUITE_INIT
		'' din coduri, nu din literale
		plain = wchr( 97, &h219, 34, 98, 92, 110, &h20AC, &hD83D, &hDE00 )
		#if sizeof( wstring ) = 4
			plain = wchr( 97, &h219, 34, 98, 92, 110, &h20AC, &h1F600 )
		#endif
		esc = wchr( 97, &h219, 34, 98, 10, 92, &h21B, &h219 )
		noesc = wchr( 92, &h219 )
		return 0
	END_SUITE_INIT

	TEST( direct )
		CHECK_LITERALS( )
		CU_ASSERT( LIT_PLAIN = plain )
		CU_ASSERT( LIT_ESC = esc )
		CU_ASSERT( LIT_NOESC = noesc )
	END_TEST

	TEST( generic_body )
		Gen( 1 )
	END_TEST

	TEST( lambda_body )
		dim f as sub( ) = sub( )
			CHECK_LITERALS( )
		end sub
		f( )
	END_TEST

	TEST( static_for_body )
		static for each v in enumof( E )
			CHECK_LITERALS( )
		next
	END_TEST

	'' \u și \U în lungimea literalului
	TEST( escape_size )
		CU_ASSERT_EQUAL( sizeof( !"\u0041z" ), 3 * sizeof( wstring ) )
		CU_ASSERT_EQUAL( sizeof( !"\U00000042z" ), 3 * sizeof( wstring ) )
		CU_ASSERT( !"\u0041\377\U00000042z" = wchr( 65, 377, 66, 122 ) )
		#if sizeof( wstring ) = 2
			CU_ASSERT_EQUAL( sizeof( !"\U0001F601" ), 3 * sizeof( wstring ) )
		#endif
	END_TEST

END_SUITE
