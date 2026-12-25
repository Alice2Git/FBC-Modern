' TEST_MODE : COMPILE_AND_RUN_OK

'' A type named in the header of a generic, but declared after it.
''
'' Inference looks up each type name of the header among the generic's type
'' parameters.  Those are chained through the same .next as every other symbol of
'' the module, and the lookup did not stop at the last one: it went on through
'' everything declared after the generic.  A type found there counted as one more
'' type parameter, so
''   - a concrete parameter type had to bind, and two different argument types for
''     it were a conflict: error 340 (Unable to infer type arguments);
''   - 'G( of T )' was not seen as a nested position, so a generic operator was
''     not instantiated: error 20 (Type mismatch);
''   - the index was past the end of the arrays, for a symbol far enough away.
'' It was also slow: a module with GlKit.bas took 33 s instead of 0.6 s.

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

'' two parameters of the same later type, called with different argument types
function Sum3( of T )( byval a as T, byval b as Real, byval c as Real ) as Real
	return a + b + c
end function

'' a pointer to a later type, called with 0 (not a pointer)
function IsNil( of T )( byval a as T, byval p as Rec ptr ) as T
	return iif( p = 0, a, 0 )
end function

'' operators on a generic type declared later
operator + ( of T )( byref a as const Box( of T ), byref b as const Box( of T ) ) as T
	return a.v + b.v
end operator

operator - ( of T )( byref a as const Box( of T ) ) as T
	return -a.v
end operator

'' the same, for a generic procedure
function Unbox( of T )( byref a as const Box( of T ) ) as T
	return a.v
end function

'' its types come after more than FB_MAXGENERICARGS other symbols
function FarSum( of T )( byval a as T, byval b as FarReal, byval c as FarReal ) as FarReal
	return a + b + c
end function

type Real as double

type Rec
	as long id
end type

type Box( of T )
	as T v
end type

#macro ten( n )
	dim shared as long n##0, n##1, n##2, n##3, n##4, n##5, n##6, n##7, n##8, n##9
#endmacro
ten( a )
ten( b )
ten( c )
ten( d )
ten( e )
ten( f )

type FarReal as double

sub main_( )
	assert_( Sum3( 1, 2, 3.5 ) = 6.5 )
	assert_( Sum3( 1.25, 2, 3.5f ) = 6.75 )

	assert_( IsNil( 7, 0 ) = 7 )
	dim as Rec r
	assert_( IsNil( 7, @r ) = 0 )

	dim as Box( of long ) x, y
	x.v = 3
	y.v = 4
	assert_( x + y = 7 )
	assert_( -x = -3 )
	assert_( Unbox( y ) = 4 )

	dim as Box( of string ) s, t
	s.v = "ab"
	t.v = "cd"
	assert_( s + t = "abcd" )

	assert_( FarSum( 1, 2, 3.5 ) = 6.5 )
end sub

main_( )
