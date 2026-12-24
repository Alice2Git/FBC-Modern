' TEST_MODE : COMPILE_AND_RUN_OK

'' TYPEOF, SIZEOF și LEN pe un apel la o procedură generică dau tipul rezultatului.
''
'' O procedură generică era luată drept tip: 'typeof( N.H( d ) )' dădea error 335
'' (Generic used without a type argument list), iar 'typeof( M( of short )( 1 ) )'
'' îi compila corpul ca pe al unui TYPE și dădea error 256.

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

#macro sametype( a, b )
	#if typeof( a ) <> typeof( b )
		#print typeof( a )
		#error alt tip
	#endif
#endmacro

namespace N
	type Pt
		x as long
		y as double
	end type

	type Box( of T )
		as T v
	end type

	function H( of T )( byval x as T ) as T
		return x
	end function

	function MakePt( of T )( byval x as T ) as Pt
		return type<Pt>( 1, 2.5 )
	end function

	function MakeBox( of T )( byval x as T ) as Box( of T )
		dim b as Box( of T )
		b.v = x
		return b
	end function

	'' același nume: o procedură normală și una generică
	function Over overload ( byval x as string ) as long
		return 1
	end function
	function Over( of T )( byref x as const T ) as T
		return x
	end function

	namespace Inner
		function PtrTo( of T )( byval x as T ) as T ptr
			return 0
		end function
	end namespace
end namespace

function M( of T )( byval x as T ) as T
	return x
end function

dim shared d as double = 2.5
dim shared s as string

'' calificat cu namespace, tipul dedus sau scris
sametype( N.H( d ), double )
sametype( .N.H( d ), double )
sametype( N.H( of short )( 1 ), short )
sametype( N.MakePt( d ), N.Pt )
sametype( N.MakePt( d ).y, double )
sametype( N.MakePt( of long )( 1 ).x, long )
sametype( N.MakeBox( d ), N.Box( of double ) )
sametype( N.MakeBox( of byte )( 1 ).v, byte )
sametype( N.Inner.PtrTo( d ), double ptr )
sametype( *N.Inner.PtrTo( d ), double )
sametype( N.Over( s ), long )
sametype( N.Over( d ), double )
sametype( N.Over( of short )( 1 ), short )

'' necalificat
sametype( M( d ), double )
sametype( M( of short )( 1 ), short )

'' un tip generic rămâne tip
sametype( N.Box( of long ), N.Box( of long ) )
assert_( sizeof( N.Box( of long ) ) = 4 )

'' în declarații
dim r1 as typeof( N.H( d ) ) = 1.5
assert_( r1 = 1.5 )
dim r2 as typeof( M( of short )( 1 ) ) ptr
assert_( sizeof( *r2 ) = 2 )

function Result( ) as typeof( N.H( of longint )( 0 ) )
	return &h100000000ll
end function
assert_( Result( ) = &h100000000ll )

'' SIZEOF și LEN trec prin același loc
assert_( sizeof( N.H( d ) ) = 8 )
assert_( sizeof( N.H( of short )( 1 ) ) = 2 )
assert_( sizeof( M( of short )( 1 ) ) = 2 )
assert_( len( N.H( d ) ) = 8 )
assert_( sizeof( N.MakePt( d ) ) = sizeof( N.Pt ) )

'' în corpul altui generic
function Wrap( of T )( byval x as T ) as long
	dim y as typeof( N.H( x ) ) = x
	return sizeof( y )
end function
assert_( Wrap( cshort( 1 ) ) = 2 )
assert_( Wrap( 1.5 ) = 8 )

'' cu USING
using N
sametype( H( d ), double )
sametype( H( of byte )( 1 ), byte )
sametype( MakePt( d ).x, long )
