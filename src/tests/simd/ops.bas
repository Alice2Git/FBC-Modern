'' Operatorii tipurilor SIMD built-in: rezultat lane cu lane, pe fiecare tip.
'' Aceleași valori trebuie să iasă pe toate backend-urile: gas64 și gcc emit
'' SSE, gas (x86) și llvm desfac operația lane cu lane.

#include once "fbcunit.bi"

#macro CHECK4( v, a, b, c, d )
	CU_ASSERT_EQUAL( (v).x, a )
	CU_ASSERT_EQUAL( (v).y, b )
	CU_ASSERT_EQUAL( (v).z, c )
	CU_ASSERT_EQUAL( (v).w, d )
#endmacro

#macro CHECK2( v, a, b )
	CU_ASSERT_EQUAL( (v).x, a )
	CU_ASSERT_EQUAL( (v).y, b )
#endmacro

SUITE( fbc_tests.simd.ops )

	TEST( layout_ )
		CU_ASSERT_EQUAL( sizeof( __m128 ), 16 )
		CU_ASSERT_EQUAL( sizeof( __m128d ), 16 )
		CU_ASSERT_EQUAL( sizeof( __m128i ), 16 )

		dim as __m128 f
		CU_ASSERT_EQUAL( cast( byte ptr, @f.y ) - cast( byte ptr, @f ), 4 )
		CU_ASSERT_EQUAL( cast( byte ptr, @f.w ) - cast( byte ptr, @f ), 12 )
		dim as __m128d d
		CU_ASSERT_EQUAL( cast( byte ptr, @d.y ) - cast( byte ptr, @d ), 8 )
	END_TEST

	TEST( m128_arith_ )
		dim as __m128 a = ( 1, 2, 3, 4 ), b = ( 10, 20, 30, 40 ), c

		c = a + b
		CHECK4( c, 11, 22, 33, 44 )
		c = b - a
		CHECK4( c, 9, 18, 27, 36 )
		c = a * b
		CHECK4( c, 10, 40, 90, 160 )
		c = b / a
		CHECK4( c, 10, 10, 10, 10 )

		'' operanzii nu sunt modificați
		CHECK4( a, 1, 2, 3, 4 )
		CHECK4( b, 10, 20, 30, 40 )
	END_TEST

	TEST( m128_self_ )
		dim as __m128 a = ( 1, 2, 3, 4 ), b = ( 2, 4, 8, 16 )

		a += b
		CHECK4( a, 3, 6, 11, 20 )
		a -= b
		CHECK4( a, 1, 2, 3, 4 )
		a *= b
		CHECK4( a, 2, 8, 24, 64 )
		a /= b
		CHECK4( a, 1, 2, 3, 4 )

		'' operandul e chiar destinația
		a += a
		CHECK4( a, 2, 4, 6, 8 )
	END_TEST

	TEST( m128_chain_ )
		dim as __m128 a = ( 1, 2, 3, 4 ), b = ( 10, 20, 30, 40 ), c = ( 100, 200, 300, 400 ), r

		r = a + b + c
		CHECK4( r, 111, 222, 333, 444 )
		r = a * b + c
		CHECK4( r, 110, 240, 390, 560 )
		r = c - ( a + b )
		CHECK4( r, 89, 178, 267, 356 )
		r = ( c - a ) * ( b - a ) / a
		CHECK4( r, 891, 1782, 2673, 3564 )
		r = -( a + b )
		CHECK4( r, -11, -22, -33, -44 )
	END_TEST

	TEST( m128_scalar_ )
		dim as __m128 a = ( 1, 2, 3, 4 ), r
		dim as single s = 0.5
		dim as integer k = 3

		r = a * 2
		CHECK4( r, 2, 4, 6, 8 )
		r = 2 * a
		CHECK4( r, 2, 4, 6, 8 )
		r = a * s
		CHECK4( r, 0.5, 1, 1.5, 2 )
		r = a + k
		CHECK4( r, 4, 5, 6, 7 )
		r = 12 / a
		CHECK4( r, 12, 6, 4, 3 )
		r = 10 - a
		CHECK4( r, 9, 8, 7, 6 )
		a *= 10
		CHECK4( a, 10, 20, 30, 40 )
		a -= 1.5
		CHECK4( a, 8.5, 18.5, 28.5, 38.5 )
	END_TEST

	TEST( m128_neg_ )
		dim as __m128 a = ( 1, -2, 0, 4 ), r

		r = -a
		CHECK4( r, -1, 2, 0, -4 )

		'' -0.0: doar bitul de semn se schimbă
		dim as single z = r.z
		CU_ASSERT_EQUAL( *cast( ulong ptr, @z ), &h80000000ul )

		r = +a
		CHECK4( r, 1, -2, 0, 4 )
	END_TEST

	TEST( m128_compare_ )
		dim as __m128 a = ( 1, 2, 3, 4 ), b = ( 1, 2, 3, 4 ), c = ( 1, 2, 3, 5 )

		CU_ASSERT( a = b )
		CU_ASSERT( (a <> b) = 0 )
		CU_ASSERT( (a = c) = 0 )
		CU_ASSERT( a <> c )
		CU_ASSERT( a + c <> b + b )
		CU_ASSERT( a * 2 = a + b )

		'' NaN e diferit de orice, ca la scalari
		dim as single nan_ = 0
		nan_ = nan_ / nan_
		dim as __m128 n = a
		n.z = nan_
		CU_ASSERT( (n = n) = 0 )
		CU_ASSERT( n <> n )
	END_TEST

	TEST( m128d_ )
		dim as __m128d a = ( 1.5, -2.25 ), b = ( 0.5, 4 ), r

		r = a + b
		CHECK2( r, 2, 1.75 )
		r = a - b
		CHECK2( r, 1, -6.25 )
		r = a * b
		CHECK2( r, 0.75, -9 )
		r = a / b
		CHECK2( r, 3, -0.5625 )
		r = -a
		CHECK2( r, -1.5, 2.25 )
		r = a * 2 + b
		CHECK2( r, 3.5, -0.5 )
		a += b
		CHECK2( a, 2, 1.75 )
		CU_ASSERT( a = a )
		CU_ASSERT( a <> b )

		'' precizie dublă reală, nu single
		dim as __m128d p = ( 1, 1 ), q = ( 1e-12, 1e-15 )
		r = p + q
		CU_ASSERT( r.x <> 1 )
		CU_ASSERT( r.y <> 1 )
	END_TEST

	TEST( m128i_ )
		dim as __m128i a = ( 1, -2, 3, &h7FFFFFFF ), b = ( 5, 6, 7, 1 ), r

		r = a + b
		CHECK4( r, 6, 4, 10, -2147483648 )   '' se înfășoară, ca paddd
		r = a - b
		CHECK4( r, -4, -8, -4, &h7FFFFFFE )
		r = a and b
		CHECK4( r, 1, 6, 3, 1 )
		r = a or b
		CHECK4( r, 5, -2, 7, &h7FFFFFFF )
		r = a xor b
		CHECK4( r, 4, -8, 4, &h7FFFFFFE )
		r = -a
		CHECK4( r, -1, 2, -3, -&h7FFFFFFF )
		r = a + 10
		CHECK4( r, 11, 8, 13, -2147483639 )
		a -= b
		CHECK4( a, -4, -8, -4, &h7FFFFFFE )
		CU_ASSERT( a <> b )
		CU_ASSERT( b = b )
	END_TEST

END_SUITE
