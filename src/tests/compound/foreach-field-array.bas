'' FOR EACH peste un tablou care e câmp al unui TYPE: for each e in x.items( )
''
'' Câmpul nu are o variabilă a lui, dar era tratat ca una: cod C greșit pe gcc,
'' valori greșite sau cădere la rulare pe gas64.

#include "fbcunit.bi"

SUITE( fbc_tests.compound.foreach_field_array )

	dim shared as long liveObjects, calls

	type Item
		as long value
		as string label
		declare constructor( )
		declare constructor( byval v as long )
		declare constructor( byref other as const Item )
		declare destructor( )
	end type
	constructor Item( ) : liveObjects += 1 : end constructor
	constructor Item( byval v as long ) : value = v : label = "i" & v : liveObjects += 1 : end constructor
	constructor Item( byref other as const Item ) : value = other.value : label = other.label : liveObjects += 1 : end constructor
	destructor Item( ) : liveObjects -= 1 : end destructor

	type Box
		as byte before = 1
		as long fixed(2 to 4)
		as string names(any)
		as string pair(0 to 1)
		as Item items(any)
		as double grid(any)
		as Item two(-1 to 0)
		as long after = 99
		static as long shared3(0 to 2)
		declare constructor( )
		declare constructor( byref other as const Box )
		declare function sumBare( ) as long
		declare function sumThis( ) as long
		declare const function sumConst( ) as long
	end type
	dim as long Box.shared3(0 to 2) = { 100, 200, 300 }

	constructor Box( )
		redim names(5 to 7)
		redim items(1 to 3)
		for i as integer = 5 to 7
			names(i) = "n" & i
			fixed(i - 3) = i * 10
			items(i - 4).value = i
		next
		pair(0) = "ab"
		pair(1) = "xyz"
		two(-1).value = 8
		two(0).value = 9
	end constructor

	constructor Box( byref other as const Box )
		constructor( )
	end constructor

	function Box.sumBare( ) as long
		dim as long s
		for each e in fixed
			s += e
		next
		for each e in items
			s += e.value
		next
		return s
	end function

	function Box.sumThis( ) as long
		dim as long s
		for each e in this.fixed( )
			s += e
		next
		for each e in this.items( )
			s += e.value
		next
		return s
	end function

	const function Box.sumConst( ) as long
		dim as long s
		for each byref e in this.fixed( )
			s += e
		next
		return s
	end function

	type Holder
		as long pad
		as Box inner(0 to 1)
		as Box ptr link
	end type

	function pass( byval p as Box ptr ) as Box ptr
		calls += 1
		return p
	end function

	function make( ) as Box
		calls += 1
		return Box( )
	end function

	#macro hJoin( result, collection )
		scope
			result = ""
			for each e in collection
				result &= e & ","
			next
		end scope
	#endmacro

	TEST( objects )
		dim as Box x
		dim as Box ptr p = @x
		dim as string s
		dim as integer i = 1

		hJoin( s, x.names( ) )
		CU_ASSERT_EQUAL( s, "n5,n6,n7," )
		hJoin( s, x.fixed( ) )
		CU_ASSERT_EQUAL( s, "50,60,70," )
		hJoin( s, x.pair( ) )
		CU_ASSERT_EQUAL( s, "ab,xyz," )
		hJoin( s, x.shared3( ) )
		CU_ASSERT_EQUAL( s, "100,200,300," )

		hJoin( s, p->names( ) )
		CU_ASSERT_EQUAL( s, "n5,n6,n7," )
		hJoin( s, p[0].fixed( ) )
		CU_ASSERT_EQUAL( s, "50,60,70," )

		with x
			hJoin( s, .names( ) )
			CU_ASSERT_EQUAL( s, "n5,n6,n7," )
			hJoin( s, .fixed( ) )
			CU_ASSERT_EQUAL( s, "50,60,70," )
		end with

		dim as Holder h
		h.link = @h.inner(1)
		h.inner(1).names(6) = "changed"
		h.inner(1).fixed(3) = 61
		hJoin( s, h.inner(i).names( ) )
		CU_ASSERT_EQUAL( s, "n5,changed,n7," )
		hJoin( s, h.inner(1).fixed( ) )
		CU_ASSERT_EQUAL( s, "50,61,70," )
		hJoin( s, h.link->names( ) )
		CU_ASSERT_EQUAL( s, "n5,changed,n7," )
		hJoin( s, h.inner(0).names( ) )
		CU_ASSERT_EQUAL( s, "n5,n6,n7," )

		CU_ASSERT_EQUAL( x.sumBare( ), 180 + 18 )
		CU_ASSERT_EQUAL( x.sumThis( ), 180 + 18 )
		CU_ASSERT_EQUAL( x.sumConst( ), 180 )
		CU_ASSERT_EQUAL( x.after, 99 )
	END_TEST

	TEST( objectEvaluatedOnce )
		dim as Box x
		dim as string s

		calls = 0
		hJoin( s, pass( @x )->names( ) )
		CU_ASSERT_EQUAL( s, "n5,n6,n7," )
		CU_ASSERT_EQUAL( calls, 1 )
		hJoin( s, pass( @x )->fixed( ) )
		CU_ASSERT_EQUAL( s, "50,60,70," )
		CU_ASSERT_EQUAL( calls, 2 )
	END_TEST

	'' obiectul întors prin valoare trăiește cât bucla și e distrus o dată
	TEST( temporaryObject )
		dim as long before = liveObjects
		dim as string s

		calls = 0
		hJoin( s, make( ).names( ) )
		CU_ASSERT_EQUAL( s, "n5,n6,n7," )
		hJoin( s, make( ).fixed( ) )
		CU_ASSERT_EQUAL( s, "50,60,70," )
		CU_ASSERT_EQUAL( calls, 2 )
		CU_ASSERT_EQUAL( liveObjects, before )

		for each e in make( ).items( )
			CU_ASSERT( liveObjects > before )
			if( e.value = 6 ) then exit for
		next
		CU_ASSERT_EQUAL( calls, 3 )
		CU_ASSERT_EQUAL( liveObjects, before )
	END_TEST

	TEST( byrefElements )
		dim as Box x

		for each byref e in x.names( )
			e &= "!"
		next
		CU_ASSERT_EQUAL( x.names(5) & x.names(6) & x.names(7), "n5!n6!n7!" )

		for each byref e in x.fixed( )
			e += 1
		next
		CU_ASSERT_EQUAL( x.fixed(2), 51 )
		CU_ASSERT_EQUAL( x.fixed(3), 61 )
		CU_ASSERT_EQUAL( x.fixed(4), 71 )
		CU_ASSERT_EQUAL( x.before, 1 )

		for each byref e in x.two( )
			e.value *= 2
		next
		CU_ASSERT_EQUAL( x.two(-1).value, 16 )
		CU_ASSERT_EQUAL( x.two(0).value, 18 )

		'' fără byref, elementul e o copie
		for each e in x.items( )
			e.value = 0
		next
		CU_ASSERT_EQUAL( x.items(1).value, 5 )
	END_TEST

	TEST( controlFlow )
		dim as Box x
		dim as long n, s

		'' nealocat: niciun element
		for each e in x.grid( )
			n += 1
		next
		CU_ASSERT_EQUAL( n, 0 )

		redim x.grid(-2 to 1)
		for i as integer = -2 to 1
			x.grid(i) = i
		next
		for each e as double in x.grid( )
			n += 1
			if( e = -1 ) then continue for
			s += e * 10
		next
		CU_ASSERT_EQUAL( n, 4 )
		CU_ASSERT_EQUAL( s, -10 )

		erase x.grid
		for each e in x.grid( )
			n += 1
		next
		CU_ASSERT_EQUAL( n, 4 )

		'' imbricat
		n = 0
		for each a in x.fixed( )
			for each b in x.names( )
				n += len( b )
			next
		next
		CU_ASSERT_EQUAL( n, 18 )
	END_TEST

	'' un element al unui tablou nu e tabloul: un STRING se parcurge pe octeți
	TEST( stringElement )
		dim as Box x
		dim as string v(0 to 1) = { "ab", "xyz" }
		dim as long s

		for each c in x.pair(1)
			s += c
		next
		CU_ASSERT_EQUAL( s, asc( "x" ) + asc( "y" ) + asc( "z" ) )

		s = 0
		for each c in x.names(6)
			s += c
		next
		CU_ASSERT_EQUAL( s, asc( "n" ) + asc( "6" ) )

		s = 0
		for each c in v(0)
			s += c
		next
		CU_ASSERT_EQUAL( s, asc( "a" ) + asc( "b" ) )
	END_TEST

	type Stack( of T )
		as T values(any)
		as integer count
		declare sub add( byref v as const T )
		declare function joined( ) as string
	end type

	sub Stack( of T ).add( byref v as const T )
		redim preserve this.values(0 to count)
		this.values(count) = v
		count += 1
	end sub

	function Stack( of T ).joined( ) as string
		dim as string s
		for each e in this.values( )
			s &= e & ";"
		next
		return s
	end function

	TEST( insideGenericAndLambda )
		dim as Stack( of string ) a
		dim as Stack( of long ) b
		a.add( "x" ) : a.add( "y" )
		b.add( 4 ) : b.add( 5 ) : b.add( 6 )
		CU_ASSERT_EQUAL( a.joined( ), "x;y;" )
		CU_ASSERT_EQUAL( b.joined( ), "4;5;6;" )
	END_TEST

END_SUITE
