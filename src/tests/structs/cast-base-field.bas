'' cast( Base, x ).field, cu x de un tip derivat: citire și scriere
''
'' Pe gas64, cast-ul spre bază rămânea în arbore ca o conversie struct -> tipul
'' câmpului: "Converting struct to datatype not handled 01", când x era local. Când x e
'' rezultatul unei funcții, gcc citea în tăcere altă memorie.

#include "fbcunit.bi"

SUITE( fbc_tests.structs.cast_base_field )

	#macro hType( id, T )
		type Base_##id
			as T a = 7
			as T b = 8
			as T arr(0 to 2) = { 10, 11, 12 }
		end type
		type Derived_##id extends Base_##id
			as T a = 3
			as longint big(0 to 3)
		end type
	#endmacro

	#macro hCheck( id, T )
		scope
			dim as Derived_##id x
			dim as T v

			CU_ASSERT_EQUAL( cast( Base_##id, x ).a, 7 )
			CU_ASSERT_EQUAL( cast( Base_##id, x ).b, 8 )
			CU_ASSERT_EQUAL( cast( Base_##id, x ).arr(2), 12 )
			v = cast( Base_##id, x ).a + cast( Base_##id, x ).b
			CU_ASSERT_EQUAL( v, 15 )

			cast( Base_##id, x ).a = 21
			cast( Base_##id, x ).b += 1
			cast( Base_##id, x ).arr(1) = 22
			CU_ASSERT_EQUAL( cptr( Base_##id ptr, @x )->a, 21 )
			CU_ASSERT_EQUAL( x.b, 9 )
			CU_ASSERT_EQUAL( x.arr(1), 22 )
			CU_ASSERT_EQUAL( x.a, 3 )
		end scope
	#endmacro

	hType( byte_, byte )
	hType( ubyte_, ubyte )
	hType( short_, short )
	hType( ushort_, ushort )
	hType( long_, long )
	hType( ulong_, ulong )
	hType( longint_, longint )
	hType( ulongint_, ulongint )
	hType( integer_, integer )
	hType( single_, single )
	hType( double_, double )

	TEST( numericFields )
		hCheck( byte_, byte )
		hCheck( ubyte_, ubyte )
		hCheck( short_, short )
		hCheck( ushort_, ushort )
		hCheck( long_, long )
		hCheck( ulong_, ulong )
		hCheck( longint_, longint )
		hCheck( ulongint_, ulongint )
		hCheck( integer_, integer )
		hCheck( single_, single )
		hCheck( double_, double )
	END_TEST

	type Point
		as long x, y
	end type

	enum Color
		Red = 1
		Green
	end enum

	type Root
		as long Id = 1
		as boolean Flag = true
		as Color C = Green
		as string S = "abc"
		as zstring * 8 Z = "zz"
		as Point P = ( 5, 6 )
		as Point ptr PP
		as long Low : 4 = 9
		as long High : 4 = 5
		declare function Twice( ) as long
	end type

	type Middle extends Root
		as long Id = 2
		as double S = 2.5
	end type

	type Leaf extends Middle
		as string Id = "leaf"
		as long S = 3
	end type

	function Root.Twice( ) as long
		return this.Id * 2
	end function

	sub addOne( byref n as long )
		n += 1
	end sub

	function readThrough( byref x as Leaf, byval y as Leaf ) as long
		return cast( Root, x ).Id * 100 + cast( Middle, y ).Id
	end function

	function make( ) as Leaf
		dim as Leaf x
		cast( Root, x ).Id = 77
		return x
	end function

	TEST( otherFields )
		dim as Leaf x
		dim as Point pt = ( 41, 42 )

		CU_ASSERT_EQUAL( cast( Root, x ).Id, 1 )
		CU_ASSERT_EQUAL( cast( Middle, x ).Id, 2 )
		CU_ASSERT_EQUAL( x.Id, "leaf" )
		CU_ASSERT_EQUAL( cast( Root, cast( Middle, x ) ).Id, 1 )

		CU_ASSERT_EQUAL( cast( Root, x ).Flag, true )
		CU_ASSERT_EQUAL( cast( Root, x ).C, Green )
		CU_ASSERT_EQUAL( cast( Root, x ).S, "abc" )
		CU_ASSERT_EQUAL( cast( Middle, x ).S, 2.5 )
		CU_ASSERT_EQUAL( cast( Root, x ).Z, "zz" )
		CU_ASSERT_EQUAL( cast( Root, x ).P.x, 5 )
		CU_ASSERT_EQUAL( cast( Root, x ).P.y, 6 )
		CU_ASSERT_EQUAL( cast( Root, x ).Low, 9 )
		CU_ASSERT_EQUAL( cast( Root, x ).High, 5 )
		CU_ASSERT_EQUAL( cast( Root, x ).Twice( ), 2 )

		cast( Root, x ).Flag = false
		cast( Root, x ).C = Red
		cast( Root, x ).S += "d"
		cast( Root, x ).Z = "yy"
		cast( Root, x ).P = pt
		cast( Root, x ).PP = @pt
		cast( Root, x ).High = 3
		CU_ASSERT_EQUAL( x.Flag, false )
		CU_ASSERT_EQUAL( x.C, Red )
		CU_ASSERT_EQUAL( cast( Root, x ).S, "abcd" )
		CU_ASSERT_EQUAL( x.Z, "yy" )
		CU_ASSERT_EQUAL( x.P.x, 41 )
		CU_ASSERT_EQUAL( x.P.y, 42 )
		CU_ASSERT_EQUAL( cast( Root, x ).PP->y, 42 )
		CU_ASSERT_EQUAL( x.High, 3 )
		CU_ASSERT_EQUAL( x.Low, 9 )
	END_TEST

	TEST( otherObjects )
		dim as Leaf x, arr(0 to 2)
		static as Leaf st
		dim as Leaf ptr px = @x
		dim as const Leaf cx = x
		dim as integer i = 1

		cast( Root, arr(i) ).Id = 5
		CU_ASSERT_EQUAL( cast( Root, arr(i) ).Id, 5 )
		CU_ASSERT_EQUAL( cast( Root, arr(1) ).Id, 5 )
		CU_ASSERT_EQUAL( cast( Root, arr(0) ).Id, 1 )

		cast( Root, st ).Id = 6
		CU_ASSERT_EQUAL( cast( Root, st ).Id, 6 )

		cast( Root, *px ).Id = 7
		CU_ASSERT_EQUAL( cast( Root, *px ).Id, 7 )
		CU_ASSERT_EQUAL( cast( Root, x ).Id, 7 )

		CU_ASSERT_EQUAL( cast( const Root, cx ).Id, 1 )
		CU_ASSERT_EQUAL( cast( const Root, x ).Id, 7 )
		CU_ASSERT_EQUAL( cast( const Leaf, x ).C, Green )

		CU_ASSERT_EQUAL( readThrough( x, x ), 702 )
		CU_ASSERT_EQUAL( cast( Root, make( ) ).Id, 77 )

		addOne( cast( Root, x ).Id )
		CU_ASSERT_EQUAL( cast( Root, x ).Id, 8 )

		with cast( Root, x )
			.Id += 1
			CU_ASSERT_EQUAL( .Id, 9 )
		end with
		CU_ASSERT_EQUAL( x.Id, "leaf" )
	END_TEST

	'' întoarse în registre, nu pe stivă
	type Pair
		as long a = 3, b = 4
	end type
	type SamePair extends Pair
	end type
	type Single1
		as short v = 6
	end type
	type SameSingle1 extends Single1
	end type

	function makePair( ) as SamePair
		return SamePair( )
	end function
	function makeSingle1( ) as SameSingle1
		return SameSingle1( )
	end function

	dim shared as long live, calls

	type Counted
		as long n = 5
		declare constructor( )
		declare constructor( byref other as const Counted )
		declare destructor( )
	end type
	constructor Counted( ) : live += 1 : end constructor
	constructor Counted( byref other as const Counted ) : n = other.n : live += 1 : end constructor
	destructor Counted( ) : live -= 1 : end destructor

	type Named extends Counted
		as string label = "named"
	end type

	function makeNamed( ) as Named
		calls += 1
		return Named( )
	end function

	TEST( functionResults )
		dim as function( ) as Leaf pf = @make

		CU_ASSERT_EQUAL( cast( Root, make( ) ).S, "abc" )
		CU_ASSERT_EQUAL( cast( Root, make( ) ).Twice( ), 154 )
		CU_ASSERT_EQUAL( cast( Middle, make( ) ).S, 2.5 )
		CU_ASSERT_EQUAL( cast( const Leaf, make( ) ).Id, "leaf" )
		CU_ASSERT_EQUAL( cast( Root, pf( ) ).Id, 77 )

		CU_ASSERT_EQUAL( cast( Pair, makePair( ) ).a, 3 )
		CU_ASSERT_EQUAL( cast( Pair, makePair( ) ).b, 4 )
		CU_ASSERT_EQUAL( cast( Single1, makeSingle1( ) ).v, 6 )

		CU_ASSERT_EQUAL( cast( Counted, makeNamed( ) ).n, 5 )
		CU_ASSERT_EQUAL( calls, 1 )
		CU_ASSERT_EQUAL( live, 0 )

		with cast( Counted, makeNamed( ) )
			CU_ASSERT_EQUAL( .n, 5 )
			CU_ASSERT_EQUAL( live, 1 )
		end with
		CU_ASSERT_EQUAL( calls, 2 )
		CU_ASSERT_EQUAL( live, 0 )

		scope
			dim as Counted c = cast( Counted, makeNamed( ) )
			CU_ASSERT_EQUAL( c.n, 5 )
			CU_ASSERT_EQUAL( live, 1 )
		end scope
		CU_ASSERT_EQUAL( calls, 3 )
		CU_ASSERT_EQUAL( live, 0 )
	END_TEST

END_SUITE
