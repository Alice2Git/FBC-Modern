'' Inline pentru corpurile formate din instrucțiuni (ast-inline.bas, v2): SUB-uri și
'' metode, constructori, funcții care întorc un UDT pe stivă (operator + pe un vector).
'' Rezultatele trebuie să fie identice cu apelul real, inclusiv când același obiect e
'' `this` și argument (aliasing) și când argumentele au efecte laterale. Referința pentru
'' ordinea de evaluare e același apel făcut prin pointer (care nu se inlinează), deoarece
'' ordinea diferă între backend-uri.

#include once "fbcunit.bi"

type V3
	as double x, y, z
	declare constructor( )
	declare constructor( byval x_ as double, byval y_ as double, byval z_ as double )
	declare operator += ( byref b as const V3 )
	declare sub SetXY( byval x_ as double, byval y_ as double )
	declare sub SwapXY( )
end type

constructor V3( )
end constructor

constructor V3( byval x_ as double, byval y_ as double, byval z_ as double )
	x = x_ : y = y_ : z = z_
end constructor

operator V3.+= ( byref b as const V3 )
	x += b.x : y += b.y : z += b.z
end operator

sub V3.SetXY( byval x_ as double, byval y_ as double )
	x = x_ : y = y_
end sub

'' argumentele citesc chiar câmpurile pe care corpul le scrie
sub V3.SwapXY( )
	SetXY( y, x )
end sub

operator + ( byref a as const V3, byref b as const V3 ) as V3
	return V3( a.x + b.x, a.y + b.y, a.z + b.z )
end operator

operator * ( byref a as const V3, byval s as double ) as V3
	return V3( a.x * s, a.y * s, a.z * s )
end operator

'' fără constructor: rezultatul temporar se golește la apel
type P4
	as long a, b, c, d
	as double e
end type

private function MakeP4( byval a as long, byval e as double ) as P4
	return type<P4>( a, a + 1, a + 2, a + 3, e )
end function

dim shared as long counter

private function Bump( ) as long
	counter += 1
	return counter
end function

private sub AddTo( byref acc as long, byval v as long )
	acc += v
end sub

private sub Store2( byref d as V3, byval a as double, byval b as double )
	d.x = a
	d.y = b
end sub

private sub Store3( byref d as V3, byref s as const V3 )
	d.x = s.y
	d.y = s.x
	d.z = s.z + d.x
end sub

private function SubI( byval a as long, byval b as long ) as long
	return a * 100 + b
end function

'' self-op-uri (d op= e) în corpuri inlinate; scrierea în parametrul byval nu ajunge la apelant
private sub AddShl( byval x as long, byref res as long )
	x += 1
	x shl= 2
	res = x
end sub

private sub NegL( byref x as long )
	x = -x
end sub

'' FOR pe UDT: operatorii for/step sunt SUB-uri inlinate, intercalate cu etichetele buclei
type Cnt
	i as long
	declare operator for( )
	declare operator for( byref stp as Cnt )
	declare operator step( )
	declare operator step( byref stp as Cnt )
	declare operator next( byref cond as Cnt ) as integer
	declare operator next( byref cond as Cnt, byref stp as Cnt ) as integer
end type

operator Cnt.for( )
	i = 0
end operator

operator Cnt.for( byref stp as Cnt )
	i = 0
end operator

operator Cnt.step( )
	i += 1
end operator

operator Cnt.step( byref stp as Cnt )
	i += stp.i
end operator

operator Cnt.next( byref cond as Cnt ) as integer
	return i < cond.i
end operator

operator Cnt.next( byref cond as Cnt, byref stp as Cnt ) as integer
	return i < cond.i
end operator

private sub CheckV3( byref v as const V3, byval x as double, byval y as double, byval z as double )
	CU_ASSERT_EQUAL( v.x, x )
	CU_ASSERT_EQUAL( v.y, y )
	CU_ASSERT_EQUAL( v.z, z )
end sub

SUITE( fbc_tests.optimizations.inline_stmts )

	TEST( constructors_operators )
		dim as V3 p = V3( 1, 2, 3 ), q
		CheckV3( q, 0, 0, 0 )
		q = p + p
		CheckV3( q, 2, 4, 6 )
		q += p
		CheckV3( q, 3, 6, 9 )
		dim as V3 r = p * 2 + q
		CheckV3( r, 5, 10, 15 )
		r = (p * 0.5 + q) * 2
		CheckV3( r, 7, 14, 21 )
		CU_ASSERT_EQUAL( (p + q).y, 8 )
	END_TEST

	TEST( aliasing )
		dim as V3 q = V3( 3, 6, 9 )
		q = q + q
		CheckV3( q, 6, 12, 18 )
		q += q
		CheckV3( q, 12, 24, 36 )
		q.SwapXY( )
		CheckV3( q, 24, 12, 36 )
		q = V3( q.y, q.x, q.z )
		CheckV3( q, 12, 24, 36 )
		Store2( q, q.y, q.x )
		CheckV3( q, 24, 12, 36 )
		Store3( q, q )
		CheckV3( q, 12, 12, 48 )

		dim as long n = 21
		AddTo( n, n )
		CU_ASSERT_EQUAL( n, 42 )
	END_TEST

	TEST( argument_order )
		dim as sub( byref as V3, byval as double, byval as double ) pstore = @Store2
		dim as sub( byref as long, byval as long ) padd = @AddTo
		dim as function( byval as long, byval as long ) as long psub = @SubI
		dim as V3 v1, v2
		dim as long ref = any, got = any

		counter = 0 : pstore( v1, Bump( ), counter )
		counter = 0 : Store2( v2, Bump( ), counter )
		CheckV3( v2, v1.x, v1.y, 0 )

		counter = 0 : pstore( v1, counter, Bump( ) )
		counter = 0 : Store2( v2, counter, Bump( ) )
		CheckV3( v2, v1.x, v1.y, 0 )

		counter = 5 : padd( counter, Bump( ) ) : ref = counter
		counter = 5 : AddTo( counter, Bump( ) ) : got = counter
		CU_ASSERT_EQUAL( got, ref )

		counter = 0 : ref = psub( Bump( ), counter )
		counter = 0 : got = SubI( Bump( ), counter )
		CU_ASSERT_EQUAL( got, ref )

		counter = 0 : ref = psub( counter, Bump( ) )
		counter = 0 : got = SubI( counter, Bump( ) )
		CU_ASSERT_EQUAL( got, ref )

		'' argumente calculate (CONV, BOP) și operanzi de memorie indexați: pe gas64 primele
		'' se evaluează la locul lor, la ultimii doar adresa (valoarea e citită la apel)
		dim as long a(0 to 3) = { 7, 9, 11, 13 }
		counter = 0 : ref = psub( Bump( ), counter + 0 )
		counter = 0 : got = SubI( Bump( ), counter + 0 )
		CU_ASSERT_EQUAL( got, ref )

		counter = 0 : ref = psub( Bump( ), a(counter) )
		counter = 0 : got = SubI( Bump( ), a(counter) )
		CU_ASSERT_EQUAL( got, ref )

		counter = 0 : pstore( v1, Bump( ), counter * 2 )
		counter = 0 : Store2( v2, Bump( ), counter * 2 )
		CheckV3( v2, v1.x, v1.y, 0 )

		counter = 0 : pstore( v1, Bump( ), a(counter) )
		counter = 0 : Store2( v2, Bump( ), a(counter) )
		CheckV3( v2, v1.x, v1.y, 0 )
	END_TEST

	TEST( arrays_pointers )
		dim as V3 pts(0 to 3)
		for i as long = 0 to 3
			CheckV3( pts(i), 0, 0, 0 )
		next
		for i as long = 0 to 3
			pts(i) = V3( i, 2 * i, 3 )
		next
		CheckV3( pts(2), 2, 4, 3 )
		dim as long i = 1
		pts(i) += pts(i + 1)
		CheckV3( pts(1), 3, 6, 6 )
		pts(i) = pts(i) + pts(i) * 0.5
		CheckV3( pts(1), 4.5, 9, 9 )

		dim as V3 ptr pp = @pts(2)
		*pp += *pp
		CheckV3( pts(2), 4, 8, 6 )
		pp->SwapXY( )
		CheckV3( pts(2), 8, 4, 6 )
		pp += 1
		pp->SetXY( pp->y + 1, pp->x + 1 )
		CheckV3( pts(3), 7, 4, 3 )

		dim as V3 sum
		for j as long = 0 to 3
			sum += pts(j) * 0.5 + pts(j)
		next
		CheckV3( sum, 29.25, 25.5, 31.5 )
	END_TEST

	TEST( result_without_ctor )
		dim as P4 r = MakeP4( 10, 1.5 )
		CU_ASSERT_EQUAL( r.a, 10 )
		CU_ASSERT_EQUAL( r.b, 11 )
		CU_ASSERT_EQUAL( r.c, 12 )
		CU_ASSERT_EQUAL( r.d, 13 )
		CU_ASSERT_EQUAL( r.e, 1.5 )
		CU_ASSERT_EQUAL( MakeP4( 1, 0 ).d, 4 )
	END_TEST

	TEST( self_ops )
		dim as long n = 5, r
		AddShl( n, r )
		CU_ASSERT_EQUAL( n, 5 )
		CU_ASSERT_EQUAL( r, 24 )
		NegL( n )
		CU_ASSERT_EQUAL( n, -5 )

		dim as long a(0 to 3) = { 1, 2, 3, 4 }
		for k as integer = 0 to 3
			AddShl( a(k), a(3 - k) )
		next
		CU_ASSERT_EQUAL( a(0), 36 )
		CU_ASSERT_EQUAL( a(1), 52 )
		CU_ASSERT_EQUAL( a(2), 12 )
		CU_ASSERT_EQUAL( a(3), 8 )
	END_TEST

	TEST( udt_for_loop )
		dim as integer count = 0
		dim as Cnt e = ( 5 ), one = ( 1 ), s = ( 2 )
		for c as Cnt = e to e step one
			count += 1
			if( count > 100 ) then exit for
		next
		CU_ASSERT_EQUAL( count, 5 )

		count = 0
		for c as Cnt = e to e step s
			count += 1
			if( count > 100 ) then exit for
		next
		CU_ASSERT_EQUAL( count, 3 )
	END_TEST

END_SUITE
