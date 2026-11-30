
AddComponent :: (ecs: *EntityComponentSystem, entity: *Entity, $T: Type)
{
	#assert is_subclass_of(type_info(T), "IEntityComponent");
	
	componentTypeInfo := type_info(T);

	if table_contains(*entity.Components, componentTypeInfo)
	{
		print("This entity already has a component of this type (%).\n", componentTypeInfo.name);
		return;
	}

	array := _GetComponentArray(ecs, T);

	if !array
	{
		print("Failed to retrieve the underlying array of the given type (%) in the ecs.\n", componentTypeInfo.name);
		return;
	}

	array_add(array, T.{});
	table_add(*entity.Components, componentTypeInfo, cast(u32) array.count - 1);
}

GetComponent :: (ecs: *EntityComponentSystem, entity: *Entity, $T: Type) -> *T
{
	#assert is_subclass_of(type_info(T), "IEntityComponent");

	componentTypeInfo := type_info(T);
	index, success := table_find(*entity.Components, componentTypeInfo);
	
	if !success
	{
		print("The entity does not have this component in it's underlying 'Components' table.\n");
		return null;
	}
	
	array := _GetComponentArray(ecs, T);

	return *array.data[index];
}

HasComponent :: (ecs: *EntityComponentSystem, entity: *Entity, $T: Type) -> bool
{
	#assert is_subclass_of(type_info(T), "IEntityComponent");

	componentTypeInfo := type_info(T);
	index, success := table_find(*entity.Components, componentTypeInfo);

	if !success
		return false;

	array := _GetComponentArray(ecs, T);

	if index >= array.count
	{
		print("Somehow the entity holds an invalid index to the underlying array of structs for this component (%). Array size: %, index: %. This is a critical error.\n",
			componentTypeInfo.name, array.count, index);
		return false;
	}

	return true;
}

// In the 'private' functions of this module, we dont assert if T is a subclass of IEntityComponent
// since these functions should be only called from 'public' functions that already do so

_GetComponentArray :: (ecs: *EntityComponentSystem, $T: Type) -> *[..] T
{
	OFFSET :: #run _ComponentArrayOffset(T);
	#assert OFFSET >= 0 "EntityComponentSystem has no array of this component type.";

	return cast(*[..] T) (cast(*u8) ecs + OFFSET);
}

_ComponentArrayOffset :: ($T: Type) -> s64
{
	for type_info(EntityComponentSystem).members
	{
		if it.type.type != .ARRAY
			continue;
		
		arrayTypeInfo := cast(*Type_Info_Array) it.type;

		if arrayTypeInfo.array_type != .RESIZABLE
			continue;

		if arrayTypeInfo.element_type == type_info(T)
			return it.offset_in_bytes;
	}

	return -1;
}


#import, file "IEntityComponent.jai";

#import "Basic";
#import "Compiler";
#import "Hash_Table";
