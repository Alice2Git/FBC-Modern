'' Tipurile SIMD sunt UDT-uri de 16 bytes: trec prin ABI-ul UDT existent.
'' Aici se verifică exact căile pe care gas64 a avut bug-uri înainte:
'' argumente amestecate întregi/float/UDT, mai multe decât registrele de
'' parametri, și UDT-uri mari returnate prin valoare.

#include once "fbcunit.bi"

#macro CHECK4( v, a, b, c, d )
	CU_ASSERT_EQUAL( (v).x, a )
	CU_ASSERT_EQUAL( (v).y, b )
	CU_ASSERT_EQUAL( (v).z, c )
	CU_ASSERT_EQUAL( (v).w, d )
#endmacro

'' 4 x 16 = 64 bytes, iar Mat4x = 80 bytes (peste limita de 64)
type Mat4
	as __m128 r(0 to 3)
end type

type Mat4x
	as __m128 r(0 to 3)
	as __m128 t
end type

private function AddV( byval a as __m128, byval b as __m128 ) as __m128
	return a + b
end function

private function AddD( byval a as __m128d, byval b as __m128d ) as __m128d
	return a + b
end function

private function SubI( byval a as __m128i, byval b as __m128i ) as __m128i
	return a - b
end function

'' parametri amestecați, mai mulți decât registrele (4 pe win64, 6+8 pe SysV)
private function Mixed _
	( _
		byval k as integer, _
		byval a as __m128, _
		byval s as double, _
		byval b as __m128, _
		byval c as byte, _
		byval d as __m128, _
		byval f as single, _
		byval e as __m128 _
	) as __m128

	return ( a + b ) * k + ( d - e ) * s + c + f
end function

'' rezultat: fiecare rând al lui m înmulțit cu lane-ul corespunzător din v
private function MulRows( byref m as const Mat4, byval v as __m128 ) as Mat4
	dim as Mat4 r
	r.r(0) = m.r(0) * v.x
	r.r(1) = m.r(1) * v.y
	r.r(2) = m.r(2) * v.z
	r.r(3) = m.r(3) * v.w
	return r
end function

private function MakeMat4x( byval s as single ) as Mat4x
	dim as Mat4x r
	for i as integer = 0 to 3
		dim as __m128 row = ( s, s, s, s )
		r.r(i) = row * ( i + 1 )
	next
	r.t = r.r(0) + r.r(3)
	return r
end function

'' M * v pe coloane, ca într-o transformare 4x4 din Geom3DKit
private function Transform( byref m as const Mat4, byval v as __m128 ) as __m128
	return m.r(0) * v.x + m.r(1) * v.y + m.r(2) * v.z + m.r(3) * v.w
end function

private function SumRec( byval v as __m128, byval n as integer ) as __m128
	if( n = 0 ) then
		return v
	end if
	return v + SumRec( v, n - 1 )
end function

SUITE( fbc_tests.simd.abi )

	TEST( byval_return_ )
		dim as __m128 a = ( 1, 2, 3, 4 ), b = ( 10, 20, 30, 40 )
		dim as __m128 r = AddV( a, b )
		CHECK4( r, 11, 22, 33, 44 )
		r = AddV( AddV( a, a ), AddV( b, b ) )
		CHECK4( r, 22, 44, 66, 88 )

		dim as __m128d d = ( 0.5, 1.5 ), e = AddD( d, d )
		CU_ASSERT_EQUAL( e.x, 1 )
		CU_ASSERT_EQUAL( e.y, 3 )

		dim as __m128i i = ( 5, 6, 7, 8 ), j = ( 1, 1, 1, 1 ), k = SubI( i, j )
		CHECK4( k, 4, 5, 6, 7 )
	END_TEST

	TEST( mixed_args_ )
		dim as __m128 a = ( 1, 2, 3, 4 ), b = ( 1, 1, 1, 1 ), d = ( 10, 10, 10, 10 ), e = ( 2, 4, 6, 8 )
		'' (a+b)*3 + (d-e)*0.5 + 7 + 0.25
		dim as __m128 r = Mixed( 3, a, 0.5, b, 7, d, 0.25, e )
		CHECK4( r, 17.25, 19.25, 21.25, 23.25 )
	END_TEST

	TEST( big_udt_return_ )
		dim as Mat4 m
		for i as integer = 0 to 3
			dim as __m128 row = ( 1, 2, 3, 4 )
			m.r(i) = row + i
		next
		dim as __m128 v = ( 1, 10, 100, 1000 )

		dim as Mat4 p = MulRows( m, v )
		CHECK4( p.r(0), 1, 2, 3, 4 )
		CHECK4( p.r(1), 20, 30, 40, 50 )
		CHECK4( p.r(2), 300, 400, 500, 600 )
		CHECK4( p.r(3), 4000, 5000, 6000, 7000 )

		dim as Mat4x x = MakeMat4x( 2 )
		CHECK4( x.r(0), 2, 2, 2, 2 )
		CHECK4( x.r(3), 8, 8, 8, 8 )
		CHECK4( x.t, 10, 10, 10, 10 )
	END_TEST

	TEST( transform_ )
		'' rotație de 90 de grade în jurul lui Z, plus translație (5, 6, 7)
		dim as Mat4 m
		m.r(0) = type<__m128>( 0, 1, 0, 0 )
		m.r(1) = type<__m128>( -1, 0, 0, 0 )
		m.r(2) = type<__m128>( 0, 0, 1, 0 )
		m.r(3) = type<__m128>( 5, 6, 7, 1 )

		dim as __m128 p = ( 1, 2, 3, 1 )
		dim as __m128 q = Transform( m, p )
		CHECK4( q, 3, 7, 10, 1 )
	END_TEST

	TEST( recursion_ )
		dim as __m128 v = ( 1, 2, 3, 4 )
		dim as __m128 r = SumRec( v, 9 )
		CHECK4( r, 10, 20, 30, 40 )
	END_TEST

END_SUITE
