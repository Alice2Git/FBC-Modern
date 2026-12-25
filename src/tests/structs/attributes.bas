'' atribute '[...]': declarațiile care le poartă se compilează ca înainte
''
'' Avertismentele sunt verificate în tests/warnings/attributes.bas, erorile în
'' tests/errors/attribute-errors.bas.

#include "fbcunit.bi"

#if __FB_ATTRIBUTES__ < 1
	#error "__FB_ATTRIBUTES__"
#endif

#define OLD_API [deprecated( "old" )]

SUITE( fbc_tests.structs.attributes )

	type Plain
		x as byte
		y as double
		as short a, b
		list( 0 to 2 ) as long
		union
			i as long
			f as single
		end union
		t : 3 as long
		s as string
	end type

	'' aceeași structură, cu atribute în toate pozițiile permise
	[deprecated( "nou" ), must_use]
	type Marked
		[deprecated] x as byte
		[deprecated( "y" )]
		y as double
		[deprecated] as short a, b
		[deprecated] list( 0 to 2 ) as long
		union
			[deprecated] i as long
			f as single
		end union
		[deprecated] t : 3 as long
		[deprecated] dim s as string
	end type

	'' [deprecated] și aici: codul vechi folosește cod vechi fără avertismente
	[deprecated] sub hCheckLayout( )
		CU_ASSERT_EQUAL( sizeof( Marked ), sizeof( Plain ) )
		CU_ASSERT_EQUAL( offsetof( Marked, y ), offsetof( Plain, y ) )
		CU_ASSERT_EQUAL( offsetof( Marked, b ), offsetof( Plain, b ) )
		CU_ASSERT_EQUAL( offsetof( Marked, list(1) ), offsetof( Plain, list(1) ) )
		CU_ASSERT_EQUAL( offsetof( Marked, i ), offsetof( Plain, i ) )
		CU_ASSERT_EQUAL( offsetof( Marked, s ), offsetof( Plain, s ) )
	end sub

	enum Values
		[deprecated] A
		B = 5, [deprecated( "c" )] C
		[deprecated]
		D
	end enum

	[deprecated] sub hCheckEnum( )
		CU_ASSERT_EQUAL( A, 0 )
		CU_ASSERT_EQUAL( B, 5 )
		CU_ASSERT_EQUAL( C, 6 )
		CU_ASSERT_EQUAL( D, 7 )
	end sub

	[must_use] function Twice( byval n as long ) as long
		return n * 2
	end function

	OLD_API function OldTwice( byval n as long ) as long
		return n * 2
	end function

	[must_use]	'' comentariu
	[deprecated]

	private function Two( ) as long
		return OldTwice( 1 )
	end function

	[deprecated] sub hCheckProcs( )
		CU_ASSERT_EQUAL( Twice( 3 ), 6 )
		CU_ASSERT_EQUAL( OldTwice( 3 ), 6 )
		CU_ASSERT_EQUAL( Two( ), 2 )
	end sub

	[must_use] type Box( of T )
		[deprecated] v as T
		[must_use] declare function Get( ) as T
		[deprecated] declare sub Set( byval n as T )
	end type

	function Box( of T ).Get( ) as T
		return this.v
	end function

	sub Box( of T ).Set( byval n as T )
		this.v = n
	end sub

	[must_use] function Greater( of T )( byval a as T, byval b as T ) as T
		return iif( a > b, a, b )
	end function

	[deprecated] sub hCheckGenerics( )
		dim b as Box( of long )
		dim s as Box( of string )
		b.Set( 4 )
		s.Set( "abc" )
		CU_ASSERT_EQUAL( b.Get( ), 4 )
		CU_ASSERT_EQUAL( s.Get( ), "abc" )
		CU_ASSERT_EQUAL( Greater( 3, 7 ), 7 )
		CU_ASSERT_EQUAL( Greater( of string )( "a", "b" ), "b" )
	end sub

	TEST( declarations )
		hCheckLayout( )
		hCheckEnum( )
		hCheckProcs( )
		hCheckGenerics( )
	END_TEST

	'' numele atributelor rămân identificatori
	TEST( names )
		dim as long deprecated = 1, must_use = 2
		deprecated += must_use
		CU_ASSERT_EQUAL( deprecated, 3 )

		type T
			deprecated as long
			must_use( 0 to 1 ) as long
		end type

		dim x as T
		x.deprecated = 4
		x.must_use(1) = 5
		CU_ASSERT_EQUAL( x.deprecated + x.must_use(1), 9 )
	END_TEST

END_SUITE
