'' [must_use] și [deprecated( "mesaj" )]: ce se semnalează și ce nu
''
'' Numele tipărit cu #print e folosirea care trebuie să dea avertismentele de
'' sub ea.

#macro check( stmt... )
	#print stmt
	stmt
#endmacro

const MSG = "message from a const"

'' ---------------------------------------------------------- declarații

[must_use] function Calc( ) as long
	return 1
end function

[must_use] function CalcRef( ) byref as long
	static as long x
	return x
end function

'' atributul e doar pe prototip
[must_use] declare function Late( byval x as long ) as long
[deprecated( "use New1" )] declare sub Old1( )

sub Old1( )
end sub

function Late( byval x as long ) as long
	return x
end function

'' doar una dintre variantele overload
[must_use] declare function Ov overload( byval x as long ) as long
declare function Ov( byval x as double ) as long

function Ov( byval x as long ) as long
	return x
end function

function Ov( byval x as double ) as long
	return x
end function

[deprecated] sub Old0( )
end sub

[Deprecated( MSG ), MUST_USE]
'' un comentariu și un rând gol între atribute și declarație

function Both( ) as long
	return 1
end function

[must_use] union Num
	as long i
	as single f
end union

function MakeNum( ) as Num
	return type<Num>( 1 )
end function

[deprecated( "use Rec2" )] type Rec1
	as long v
	declare function Clone( ) as Rec1
end type

function Rec1.Clone( ) as Rec1
	dim as Rec1 r
	return r
end function

type Rec2 extends object
	[deprecated( "use w" )] v as long
	[deprecated] as long a, b
	w as long
	[deprecated( "array" )] list( 0 to 3 ) as long
	union
		[deprecated] u1 as long
		u2 as long
	end union
	[must_use] declare virtual function Load( ) as long
	[deprecated( "method" )] declare sub Save( )
end type

function Rec2.Load( ) as long
	return 1
end function

sub Rec2.Save( )
end sub

[deprecated( "enum" )] enum Color
	RED
end enum

enum Mode
	[deprecated( "use FAST" )] QUICK = 3
	FAST, [deprecated] SLOW
end enum

[deprecated( "renamed" )] type OldName as Rec2

type Box( of T )
	[deprecated( "field" )] v as T
	w as T
	[must_use] declare function Get( ) as T
end type

function Box( of T ).Get( ) as T
	return this.w
end function

[deprecated( "use Box" ), must_use] type OldBox( of T )
	v as T
	declare function Clone( ) as OldBox( of T )
end type

function OldBox( of T ).Clone( ) as OldBox( of T )
	return this
end function

[must_use, deprecated( "use iif" )] function Greater( of T )( byval a as T, byval b as T ) as T
	return iif( a > b, a, b )
end function

'' cod vechi care folosește cod vechi, și într-un lambda
[deprecated] function OldUser( byval p as Rec1 ptr ) as long
	Old1( )
	dim as Rec1 r
	var f = function( ) as long
		Old1( )
		return 1
	end function
	return f( ) + r.v
end function

'' ---------------------------------------------------------- folosiri

dim as Rec2 r2
dim as Box( of long ) bx

#print "no warnings:"
dim as long x = Calc( )
if( Late( 1 ) ) then x += 1
Ov( 1.5 )
r2.w = r2.Load( )
CalcRef( ) = 2
bx.w = bx.Get( )
'' numele atributelor nu sunt cuvinte cheie
dim as long deprecated = 1, must_use = 2
deprecated += must_use

#print "must_use:"
check( Calc( ) )
check( CalcRef( ) )
check( Late( 1 ) )
check( Late 1 )
check( Ov( 1 ) )
check( MakeNum( ) )
check( r2.Load( ) )
check( bx.Get( ) )

#print "deprecated:"
check( Old1( ) )
check( Old0 )
check( dim as any ptr pf = @Old1 )
check( dim as Rec1 r1 )
check( x = sizeof( Rec1 ) )
check( r2.v = 1 )
check( r2.a = r2.b )
check( r2.list( 1 ) = 1 )
check( r2.u1 = 1 )
check( r2.Save( ) )
with r2
	check( .v = 2 )
end with
check( x = offsetof( Rec2, v ) )
check( dim as Color c )
check( x = QUICK )
check( x = Mode.SLOW )
check( dim as OldName n )
check( bx.v = 1 )
check( x = OldUser( 0 ) )

#print "both:"
check( Both( ) )
check( Greater( 1, 2 ) )
check( Greater( of long )( 1, 2 ) )
check( dim as OldBox( of long ) ob )
check( ob.Clone( ) )
