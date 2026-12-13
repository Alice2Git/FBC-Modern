'' Tipurile AVX: __m256 (8 x single) și __m256d (4 x double). Aceleași valori
'' trebuie să iasă pe toate backend-urile: gas64 emite AVX, gcc extensii
'' vectoriale de 32 de bytes (AVX sau două jumătăți SSE), gas (x86) și llvm
'' desfac operația lane cu lane.
''
'' Testele rulează instrucțiuni AVX pe gas64: procesorul trebuie să aibă AVX.

#include once "fbcunit.bi"

#macro CHECK8( v, a0, a1, a2, a3, a4, a5, a6, a7 )
	CU_ASSERT_EQUAL( (v).V0, a0 )
	CU_ASSERT_EQUAL( (v).V1, a1 )
	CU_ASSERT_EQUAL( (v).V2, a2 )
	CU_ASSERT_EQUAL( (v).V3, a3 )
	CU_ASSERT_EQUAL( (v).V4, a4 )
	CU_ASSERT_EQUAL( (v).V5, a5 )
	CU_ASSERT_EQUAL( (v).V6, a6 )
	CU_ASSERT_EQUAL( (v).V7, a7 )
#endmacro

#macro CHECK4( v, a, b, c, d )
	CU_ASSERT_EQUAL( (v).x, a )
	CU_ASSERT_EQUAL( (v).y, b )
	CU_ASSERT_EQUAL( (v).z, c )
	CU_ASSERT_EQUAL( (v).w, d )
#endmacro

namespace fbc_tests.simd.avx_

type Holder
	as integer tag
	as __m256 a
	as __m256d d(0 to 1)
end type

'' 64 de bytes: două __m256 returnate prin valoare
type Pair256
	as __m256 lo, hi
end type

private function Add8( byval a as __m256, byval b as __m256 ) as __m256
	return a + b
end function

private function Mul4( byval a as __m256d, byref b as const __m256d ) as __m256d
	return a * b
end function

private function Scale( byref p as const Pair256, byval s as single ) as Pair256
	dim as Pair256 r
	r.lo = p.lo * s
	r.hi = p.hi * s
	return r
end function

private function Transform( byval m as const __m256d ptr, byref p as const __m256d ) as __m256d
	return m[0] * p.x + m[1] * p.y + m[2] * p.z + m[3] * p.w
end function

private function SumRec( byval v as __m256, byval n as integer ) as __m256
	if( n = 0 ) then
		return v
	end if
	return SumRec( v + 1, n - 1 )
end function

dim shared as __m256d sharedVec
dim shared as integer calls

private function Counted( byval v as __m256d ) as __m256d
	calls += 1
	return v
end function

end namespace

using fbc_tests.simd.avx_

SUITE( fbc_tests.simd.avx )

	TEST( layout_ )
		CU_ASSERT_EQUAL( sizeof( __m256 ), 32 )
		CU_ASSERT_EQUAL( sizeof( __m256d ), 32 )

		dim as __m256 f
		CU_ASSERT_EQUAL( cast( byte ptr, @f.V1 ) - cast( byte ptr, @f ), 4 )
		CU_ASSERT_EQUAL( cast( byte ptr, @f.V7 ) - cast( byte ptr, @f ), 28 )
		dim as __m256d d
		CU_ASSERT_EQUAL( cast( byte ptr, @d.y ) - cast( byte ptr, @d ), 8 )
		CU_ASSERT_EQUAL( cast( byte ptr, @d.w ) - cast( byte ptr, @d ), 24 )
	END_TEST

	TEST( m256_arith_ )
		dim as __m256 a = ( 1, 2, 3, 4, 5, 6, 7, 8 ), b = ( 10, 20, 30, 40, 50, 60, 70, 80 ), c

		c = a + b
		CHECK8( c, 11, 22, 33, 44, 55, 66, 77, 88 )
		c = b - a
		CHECK8( c, 9, 18, 27, 36, 45, 54, 63, 72 )
		c = a * b
		CHECK8( c, 10, 40, 90, 160, 250, 360, 490, 640 )
		c = b / a
		CHECK8( c, 10, 10, 10, 10, 10, 10, 10, 10 )

		'' operanzii nu sunt modificați
		CHECK8( a, 1, 2, 3, 4, 5, 6, 7, 8 )
		CHECK8( b, 10, 20, 30, 40, 50, 60, 70, 80 )
	END_TEST

	TEST( m256_self_ )
		dim as __m256 a = ( 1, 2, 3, 4, 5, 6, 7, 8 ), b = ( 2, 4, 8, 16, 2, 4, 8, 16 )

		a += b
		CHECK8( a, 3, 6, 11, 20, 7, 10, 15, 24 )
		a -= b
		CHECK8( a, 1, 2, 3, 4, 5, 6, 7, 8 )
		a *= b
		CHECK8( a, 2, 8, 24, 64, 10, 24, 56, 128 )
		a /= b
		CHECK8( a, 1, 2, 3, 4, 5, 6, 7, 8 )

		'' operandul e chiar destinația
		a += a
		CHECK8( a, 2, 4, 6, 8, 10, 12, 14, 16 )
	END_TEST

	TEST( m256_chain_scalar_ )
		dim as __m256 a = ( 1, 2, 3, 4, 5, 6, 7, 8 ), b = ( 10, 20, 30, 40, 50, 60, 70, 80 ), r
		dim as integer k = 3

		r = a * b + a - b / 10
		CHECK8( r, 10, 40, 90, 160, 250, 360, 490, 640 )
		r = a * 2
		CHECK8( r, 2, 4, 6, 8, 10, 12, 14, 16 )
		r = 100 - a
		CHECK8( r, 99, 98, 97, 96, 95, 94, 93, 92 )
		r = 840 / a
		CHECK8( r, 840, 420, 280, 210, 168, 140, 120, 105 )
		r = a + k
		CHECK8( r, 4, 5, 6, 7, 8, 9, 10, 11 )
		r *= 0.5
		CHECK8( r, 2, 2.5, 3, 3.5, 4, 4.5, 5, 5.5 )
	END_TEST

	TEST( m256_neg_ )
		dim as __m256 a = ( 1, -2, 3, -4, 0, 6, 7, 8 ), r

		r = -a
		CHECK8( r, -1, 2, -3, 4, 0, -6, -7, -8 )

		'' semnul lui zero se schimbă, ca la scalari: -(+0.0) = -0.0
		CU_ASSERT_EQUAL( *cast( ulong ptr, @r.V4 ), &h80000000ul )
		r = -r
		CU_ASSERT_EQUAL( *cast( ulong ptr, @r.V4 ), 0 )

		r = +a
		CHECK8( r, 1, -2, 3, -4, 0, 6, 7, 8 )
	END_TEST

	TEST( m256d_ops_ )
		dim as __m256d a = ( 1, 2, 3, 4 ), b = ( 0.5, 0.25, 2, -1 ), r

		r = a + b
		CHECK4( r, 1.5, 2.25, 5, 3 )
		r = a - b
		CHECK4( r, 0.5, 1.75, 1, 5 )
		r = a * b
		CHECK4( r, 0.5, 0.5, 6, -4 )
		r = a / b
		CHECK4( r, 2, 8, 1.5, -4 )
		r = a * 3 - 1
		CHECK4( r, 2, 5, 8, 11 )
		r = 1 / b
		CHECK4( r, 2, 4, 0.5, -1 )
		r = -b
		CHECK4( r, -0.5, -0.25, -2, 1 )
		r += a
		CHECK4( r, 0.5, 1.75, 1, 5 )
		r /= 2
		CHECK4( r, 0.25, 0.875, 0.5, 2.5 )

		dim as __m256d z = ( 0, 0, 0, 0 )
		z = -z
		CU_ASSERT_EQUAL( *cast( ulongint ptr, @z.z ), &h8000000000000000ull )
	END_TEST

	TEST( compare_ )
		dim as __m256 a = ( 1, 2, 3, 4, 5, 6, 7, 8 ), b = a
		CU_ASSERT( a = b )
		CU_ASSERT_FALSE( a <> b )
		b.V7 = 0
		CU_ASSERT_FALSE( a = b )
		CU_ASSERT( a <> b )

		dim as __m256 s = ( 2, 2, 2, 2, 2, 2, 2, 2 )
		CU_ASSERT( s = 2 )
		CU_ASSERT( 2 = s )
		s.V3 = 1
		CU_ASSERT( s <> 2 )

		'' un NaN e diferit de orice, inclusiv de el însuși
		dim as double zero = 0
		dim as __m256d n = ( 1, 2, 3, 4 )
		n.z = zero / zero
		CU_ASSERT_FALSE( n = n )
		CU_ASSERT( n <> n )
		dim as __m256d d = ( 1, 2, 3, 4 )
		CU_ASSERT( d = d )
	END_TEST

	TEST( operands_ )
		'' tablouri, cu un index evaluat o singură dată
		dim as __m256 arr(0 to 3)
		for i as integer = 0 to 3
			arr(i) = type<__m256>( i, i, i, i, i, i, i, i )
		next
		dim as integer idx = 0
		arr(idx + 1) += arr(3)
		CHECK8( arr(1), 4, 4, 4, 4, 4, 4, 4, 4 )

		'' pointeri
		dim as __m256 ptr p = @arr(2)
		*p = *p * arr(1)
		CHECK8( arr(2), 8, 8, 8, 8, 8, 8, 8, 8 )
		p[1] = p[-1] - p[0]
		CHECK8( arr(3), -4, -4, -4, -4, -4, -4, -4, -4 )

		'' câmpuri de UDT
		dim as Holder h
		h.a = arr(2) + 1
		CHECK8( h.a, 9, 9, 9, 9, 9, 9, 9, 9 )
		h.d(0) = type<__m256d>( 1, 2, 3, 4 )
		h.d(1) = h.d(0) * h.d(0)
		CHECK4( h.d(1), 1, 4, 9, 16 )

		'' variabile shared
		sharedVec = type<__m256d>( 1, 1, 1, 1 )
		sharedVec += h.d(1)
		CHECK4( sharedVec, 2, 5, 10, 17 )

		'' un buffer nealiniat
		dim as ubyte buf(0 to 99)
		dim as __m256d ptr u = cast( __m256d ptr, @buf(3) )
		*u = h.d(1)
		*u *= 2
		CHECK4( *u, 2, 8, 18, 32 )
		dim as __m256 ptr uf = cast( __m256 ptr, @buf(37) )
		*uf = h.a - 10
		CHECK8( *uf, -1, -1, -1, -1, -1, -1, -1, -1 )
	END_TEST

	TEST( calls_ )
		dim as __m256 a = ( 1, 2, 3, 4, 5, 6, 7, 8 )
		dim as __m256 one = ( 1, 1, 1, 1, 1, 1, 1, 1 )
		dim as __m256 r = Add8( a, a ) + Add8( a, one )
		CHECK8( r, 4, 7, 10, 13, 16, 19, 22, 25 )

		dim as __m256d d = ( 1, 2, 3, 4 )
		dim as __m256d e = Mul4( d, d ) - d
		CHECK4( e, 0, 2, 6, 12 )

		'' un apel ca operand e evaluat o singură dată
		calls = 0
		e = Counted( d ) * 2 + Counted( d )
		CU_ASSERT_EQUAL( calls, 2 )
		CHECK4( e, 3, 6, 9, 12 )

		r = SumRec( a, 5 )
		CHECK8( r, 6, 7, 8, 9, 10, 11, 12, 13 )
	END_TEST

	TEST( transform_ )
		dim as __m256d m(0 to 3) = { ( 1, 0, 0, 0 ), ( 0, 2, 0, 0 ), ( 0, 0, 3, 0 ), ( 10, 20, 30, 1 ) }
		dim as __m256d p = ( 1, 1, 1, 1 )
		dim as __m256d q = Transform( @m(0), p )
		CHECK4( q, 11, 22, 33, 1 )
	END_TEST

	TEST( big_udt_return_ )
		'' 64 de bytes returnați prin valoare, dintr-o funcție cu un parametru
		'' byref: zona bug-ului gas64 reparat de fd3bae4 (lambda-fixes)
		dim as Pair256 p
		p.lo = type<__m256>( 1, 2, 3, 4, 5, 6, 7, 8 )
		p.hi = p.lo * 10
		dim as Pair256 r = Scale( p, 2 )
		CHECK8( r.lo, 2, 4, 6, 8, 10, 12, 14, 16 )
		CHECK8( r.hi, 20, 40, 60, 80, 100, 120, 140, 160 )
	END_TEST

END_SUITE
