'' Operanzii SIMD în toate formele de lvalue și rvalue: tablouri, pointeri,
'' câmpuri, variabile statice/shared, parametri byref, rezultate de funcții,
'' memorie nealiniată. Fiecare formă ajunge în backend ca alt tip de vreg.

#include once "fbcunit.bi"

#macro CHECK4( v, a, b, c, d )
	CU_ASSERT_EQUAL( (v).x, a )
	CU_ASSERT_EQUAL( (v).y, b )
	CU_ASSERT_EQUAL( (v).z, c )
	CU_ASSERT_EQUAL( (v).w, d )
#endmacro

type Holder
	as byte pad                 '' __m128 are aliniere 4, deci m e la offset 4
	as __m128 m
	as __m128 arr(0 to 2)
end type

dim shared as __m128 sharedVec = ( 1, 2, 3, 4 )
dim shared as integer calls

private function Make( byval s as single ) as __m128
	calls += 1
	dim as __m128 r = ( s, s * 2, s * 3, s * 4 )
	return r
end function

private function Index( byval i as integer ) as integer
	calls += 1
	return i
end function

private sub AddInto( byref dst as __m128, byref src as const __m128 )
	dst += src
end sub

SUITE( fbc_tests.simd.operands )

	TEST( arrays_ )
		dim as __m128 v(0 to 3)
		for i as integer = 0 to 3
			v(i) = Make( i + 1 )
		next

		v(0) = v(1) + v(2)
		CHECK4( v(0), 5, 10, 15, 20 )
		v(3) += v(0)
		CHECK4( v(3), 9, 18, 27, 36 )

		'' indice calculat la rulare
		dim as integer k = 2
		v(k) = v(k - 1) * v(k + 1)
		CHECK4( v(2), 18, 72, 162, 288 )

		'' indicele cu efect secundar se evaluează o singură dată
		calls = 0
		v(Index( 1 )) += v(0)
		CU_ASSERT_EQUAL( calls, 1 )
		CHECK4( v(1), 7, 14, 21, 28 )
	END_TEST

	TEST( pointers_ )
		dim as __m128 a = ( 1, 2, 3, 4 ), b = ( 4, 3, 2, 1 )
		dim as __m128 ptr pa = @a, pb = @b

		*pa += *pb
		CHECK4( a, 5, 5, 5, 5 )
		dim as __m128 r = *pa * *pb
		CHECK4( r, 20, 15, 10, 5 )

		'' tablou de pointeri: adresa vine dintr-un element de tablou
		dim as __m128 ptr ps(0 to 1) = { @a, @b }
		*ps(0) = *ps(0) - *ps(1)
		CHECK4( a, 1, 2, 3, 4 )
		ps(1)[0] += ps(0)[0]
		CHECK4( b, 5, 5, 5, 5 )
	END_TEST

	TEST( fields_ )
		dim as Holder h
		h.m = Make( 1 )
		for i as integer = 0 to 2
			h.arr(i) = Make( 10 )
		next

		h.arr(1) += h.m
		CHECK4( h.arr(1), 11, 22, 33, 44 )
		h.m = h.arr(0) - h.m * 2
		CHECK4( h.m, 8, 16, 24, 32 )

		dim as Holder ptr ph = @h
		ph->arr(2) = -ph->m
		CHECK4( h.arr(2), -8, -16, -24, -32 )
	END_TEST

	TEST( statics_ )
		static as __m128 s = ( 10, 10, 10, 10 )
		s += sharedVec
		CHECK4( s, 11, 12, 13, 14 )
		sharedVec = s - sharedVec
		CHECK4( sharedVec, 10, 10, 10, 10 )
		sharedVec = type<__m128>( 1, 2, 3, 4 )
	END_TEST

	TEST( byref_ )
		dim as __m128 a = ( 1, 2, 3, 4 ), b = ( 10, 20, 30, 40 )
		AddInto( a, b )
		CHECK4( a, 11, 22, 33, 44 )
		AddInto( a, a )
		CHECK4( a, 22, 44, 66, 88 )
	END_TEST

	TEST( calls_ )
		calls = 0
		dim as __m128 r = Make( 1 ) + Make( 2 )
		CU_ASSERT_EQUAL( calls, 2 )
		CHECK4( r, 3, 6, 9, 12 )

		r = -Make( 1 ) * Make( 3 )
		CHECK4( r, -3, -12, -27, -48 )
		r += Make( 1 )
		CHECK4( r, -2, -10, -24, -44 )
		CU_ASSERT( Make( 2 ) = Make( 1 ) * 2 )
	END_TEST

	TEST( unaligned_ )
		'' load/store dintr-un buffer oarecare: e doar o copiere de UDT
		dim as single buf(0 to 8)
		for i as integer = 0 to 8
			buf(i) = i
		next

		dim as __m128 ptr p = cast( __m128 ptr, @buf(1) )
		dim as __m128 ptr q = cast( __m128 ptr, @buf(5) )
		*p += *q
		CU_ASSERT_EQUAL( buf(0), 0 )
		CU_ASSERT_EQUAL( buf(1), 6 )
		CU_ASSERT_EQUAL( buf(4), 12 )
		CU_ASSERT_EQUAL( buf(5), 5 )

		'' adresă nealiniată nici măcar la 4
		dim as ubyte raw(0 to 40)
		dim as __m128 ptr u = cast( __m128 ptr, @raw(3) )
		*u = Make( 1 )
		*u = *u * *u
		CHECK4( *u, 1, 4, 9, 16 )
	END_TEST

END_SUITE
