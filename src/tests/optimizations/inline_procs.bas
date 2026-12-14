'' Inline la nivel de AST pentru funcțiile-expresie mici (ast-inline.bas).
'' Rezultatele trebuie să fie identice cu apelul real, pe toate backend-urile:
'' constante, conversii de semn și de tip, argumente cu efecte laterale (evaluate o
'' singură dată, în ordinea fbc), byref pe câmpuri de UDT și pe elemente de tablou,
'' inline imbricat, scurt-circuitare și rezultate complet constante.

#include once "fbcunit.bi"

private function AddI( byval a as long, byval b as long ) as long
	return a + b
end function

private function DivI( byval a as long, byval b as long ) as long
	return a \ b
end function

private function LessU( byval a as ulong, byval b as ulong ) as integer
	return a < b
end function

private function Half( byval x as double ) as double
	return x / 2
end function

private function ToSingle( byval x as double ) as single
	return x
end function

private function Root( byval x as double ) as double
	return sqr( x )
end function

private function Twice( byval x as long ) as long
	return x + x
end function

private function Five( ) as long
	return 5
end function

private function ToBool( byval i as integer ) as boolean
	return i
end function

dim shared as long counter

private function Bump( ) as long
	counter += 1
	return counter
end function

type V2
	x as double
	y as double
	declare const function Len2( ) as double
end type

const function V2.Len2( ) as double
	return this.x * this.x + this.y * this.y
end function

private function Dot2( byref a as const V2, byref b as const V2 ) as double
	return a.x * b.x + a.y * b.y
end function

'' Len2 și Dot2 sunt deja inlinate în corpul lui Nested când i se capturează șablonul
private function Nested( byref a as const V2 ) as double
	return sqr( a.Len2( ) ) + Dot2( a, a )
end function

private function FirstOf( byval p as V2 ptr ) as double
	return p->x
end function

SUITE( fbc_tests.optimizations.inline_procs )

	TEST( constants )
		CU_ASSERT_EQUAL( AddI( 2, 3 ), 5 )
		CU_ASSERT_EQUAL( AddI( -7, 7 ), 0 )
		CU_ASSERT_EQUAL( DivI( 7, 2 ), 3 )
		CU_ASSERT_EQUAL( DivI( -7, 2 ), -3 )
		CU_ASSERT_EQUAL( Half( 5 ), 2.5 )
		CU_ASSERT_EQUAL( Root( 16 ), 4 )
		CU_ASSERT_EQUAL( Five( ), 5 )
		CU_ASSERT( Five( ) = 5 )
		CU_ASSERT_EQUAL( ToBool( 0 ), FALSE )
		CU_ASSERT_EQUAL( ToBool( 2 ), TRUE )
		if( Five( ) <> 5 ) then
			CU_FAIL( )
		end if
	END_TEST

	TEST( conversions )
		'' comparația rămâne fără semn, după tipul parametrului
		CU_ASSERT_EQUAL( LessU( 1, 2 ), -1 )
		CU_ASSERT_EQUAL( LessU( &hFFFFFFFF, 1 ), 0 )
		dim as long minusOne = -1
		CU_ASSERT_EQUAL( LessU( minusOne, 1 ), 0 )
		CU_ASSERT_EQUAL( ToSingle( 1.0 / 3.0 ), csng( 1.0 / 3.0 ) )
		dim as long a = 2147483647, b = 1
		CU_ASSERT_EQUAL( AddI( a, b ), clng( -2147483648 ) )
	END_TEST

	TEST( side_effects )
		counter = 0
		'' folosit de două ori în corp, evaluat o singură dată
		CU_ASSERT_EQUAL( Twice( Bump( ) ), 2 )
		CU_ASSERT_EQUAL( counter, 1 )

		'' argumentele se evaluează de la dreapta la stânga, ca la apelul real
		counter = 0
		CU_ASSERT_EQUAL( AddI( Bump( ) * 10, Bump( ) ), 21 )
		CU_ASSERT_EQUAL( counter, 2 )

		'' scurt-circuitare: partea dreaptă nu se evaluează
		counter = 0
		if( (counter > 0) andalso (Twice( Bump( ) ) > 0) ) then
			CU_FAIL( )
		end if
		CU_ASSERT_EQUAL( counter, 0 )
	END_TEST

	TEST( byref_udt )
		dim as V2 arr(0 to 3)
		for i as integer = 0 to 3
			arr(i).x = i
			arr(i).y = i * 2
		next

		dim as double s = 0
		for i as integer = 0 to 3
			s += arr(i).Len2( ) + Dot2( arr(i), arr(3 - i) )
		next
		CU_ASSERT_EQUAL( s, 90 )

		'' la egalitate exactă: pe x87 inline-ul păstrează rotunjirea la double a
		'' rezultatului; gcc -O1+ pe 32 de biți nu o păstrează nici fără acest pass
		'' (precizie extinsă x87, eșuează la fel cu fbc vechi), deci acolo cu toleranță
		#if defined( __FB_64BIT__ ) orelse (__FB_GCC__ = 0) orelse (__FB_OPTIMIZE__ = 0)
			CU_ASSERT_EQUAL( Nested( arr(2) ), sqr( 20 ) + 20 )
		#else
			CU_ASSERT( abs( Nested( arr(2) ) - (sqr( 20 ) + 20) ) < 1e-12 )
		#endif

		dim as V2 ptr pv = @arr(1)
		CU_ASSERT_EQUAL( pv->Len2( ), 5 )
		CU_ASSERT_EQUAL( Dot2( *pv, arr(2) ), 10 )
		CU_ASSERT_EQUAL( FirstOf( pv ), 1 )
		CU_ASSERT_EQUAL( FirstOf( @arr(3) ), 3 )

		'' rezultat ignorat: apelul rămâne apel
		Dot2( arr(0), arr(1) )
	END_TEST

	TEST( in_expressions )
		CU_ASSERT_EQUAL( iif( LessU( 1, 2 ), AddI( 1, 1 ), AddI( 2, 2 ) ), 2 )
		dim as long total = 0
		for i as long = 1 to 10
			total += AddI( i, Twice( i ) )
		next
		CU_ASSERT_EQUAL( total, 165 )
		select case AddI( 1, 2 )
		case 3
		case else
			CU_FAIL( )
		end select
	END_TEST

END_SUITE
