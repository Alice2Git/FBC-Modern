'' FIELDSOF( ), FIELDOF( ) și atributele de pe câmpuri și tipuri: ce nu merge
'' și cu ce mesaj

type Key attribute
	Name as string
end type

enum E
	aa
end enum

type T
	as long a
	as string b
	arr( 0 to 2 ) as long
	as const long c = 5
	bf : 3 as ulong
end type

type Other
	as long a
end type

#print === fieldsof: header ===
scope
	static for each f in fieldsof( E )
	next
	static for each f in fieldsof( long )
	next
	static for each f in fieldsof( T ptr )
	next
	static for each f in fieldsof( NoSuchType )
	next
	static for each f in enumof( T )
	next
	static for each f in fieldsof( T, all )
	next
	static for each f in fieldsof( T
	next
	static for each f in membersof( T )
	next
end scope

#print === fieldsof: a forward type ===
type Fwd as FwdT
scope
	static for each f in fieldsof( Fwd )
	next
end scope

#print === fieldsof: an attribute on a field that cannot be reached ===
type Hidden
	as long a
private:
	[Key( "x" )] as long secretOne
	as long secretTwo
end type
scope
	static for each f in fieldsof( Hidden )
		print f.Name
	next
end scope

#print === the variable: unknown property, no property, assignment ===
scope
	static for each f in fieldsof( Other )
		print f.Value
	next
	static for each f in fieldsof( Other )
		print f
	next
	static for each f in fieldsof( Other )
		f.Offset = 1
	next
	static for each f in fieldsof( Other )
		print f.Type( 1 )
	next
end scope

#print === fieldof: second argument ===
scope
	dim as T x
	print fieldof( x, a )
	print fieldof( x, "a" )
	print fieldof( x )
	static for each v in enumof( E )
		print fieldof( x, v )
	next
	static for each f in fieldsof( Other )
		print fieldof( x, f.Name )
	next
end scope

#print === fieldof: first argument ===
scope
	dim as T x, many( 0 to 1 )
	dim as T ptr px
	dim as long n
	static for each f in fieldsof( Other )
		print fieldof( x, f )
	next
	static for each f in fieldsof( Other )
		print fieldof( n, f )
	next
	static for each f in fieldsof( T )
		print fieldof( px, f )
	next
	static for each f in fieldsof( T )
		print fieldof( many, f )
	next
	static for each f in fieldsof( T )
		print fieldof( , f )
	next
	static for each f in fieldsof( T )
		print fieldof( x, f
	next
end scope

#print === fieldof: same rules as x.field ===
scope
	dim as T x
	static for each f in fieldsof( T )
		static if f.IsConst then
			fieldof( x, f ) = 1
		end if
	next
	static for each f in fieldsof( Other )
		dim as const Other co = type( 1 )
		fieldof( co, f ) = 1
	next
	static for each f in fieldsof( T )
		static if f.IsBitfield then
			print @fieldof( x, f )
		end if
	next
	static for each f in fieldsof( T )
		static if f.IsArray then
			print fieldof( x, f )
		end if
	next
	static for each f in fieldsof( T )
		static if f.IsArray then
			redim fieldof( x, f )( 0 to 5 )
		end if
	next
end scope

#print === fieldof: no procedure takes the type of the field ===
declare sub Store overload( byval x as long )
declare sub Store overload( byref x as const string )
type Mixed
	as long a
	as string b
	as Other o
	as long z
end type
sub StoreAll( of U )( byref x as const U )
	static for each f in fieldsof( U )
		Store( fieldof( x, f ) )
	next
end sub
scope
	dim as Mixed x
	StoreAll( x )
end scope

#print === hasattr, attrof on fields and types ===
scope
	static for each f in fieldsof( Other )
		print attrof( f, Key ).Name
	next
	print attrof( Other, Key ).Name
	static for each f in fieldsof( Other )
		print attrof( f.Type, Key ).Name
	next
end scope

#print === where an attribute cannot stand ===
[Key( "a" )] type Alias1 as long
[Key( "a" )] declare sub S1( )
[Key( "a" )] dim as long V1
type M
	[Key( "a" )] declare sub S2( )
	[Key( "a" )] static as long st
	[Key( "a" ), Key( "b" )] as long twice
	as long z
end type
