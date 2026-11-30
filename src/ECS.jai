
AddComponent :: (ecs: *EntityComponentSystem, entityID: u32, $T: Type)
{
	#assert is_subclass_of(type_info(T), "IEntityComponent");
	
	table := _GetComponentTable(ecs, T);

	if table_contains(table, entityID)
	{
		print("This entity (%) already has a '%' component.\n", entityID, type_info(T).name);
		return;
	}

	table_add(table, entityID, T.{});
}

RemoveComponent :: (ecs: *EntityComponentSystem, entityID: u32, $T: Type)
{
	#assert is_subclass_of(type_info(T), "IEntityComponent");
	
	table := _GetComponentTable(ecs, T);
	success := table_remove(table, entityID);

	if !success
	{
		print("Failed to remove the '%' component from this entity (%). (maybe the entity didn't have such a component?\n)"
		, type_info(T).name, entityID);
	}
}

GetComponent :: (ecs: *EntityComponentSystem, entityID: u32, $T: Type) -> *T
{
	#assert is_subclass_of(type_info(T), "IEntityComponent");
	
	table := _GetComponentTable(ecs, T);
	component := table_find_pointer(table, entityID);

	if !component
	{
		print("This entity (%) does not have a '%' component.\n", entityID, type_info(T).name);
		return null;
	}

	return component;
}

HasComponent :: (ecs: *EntityComponentSystem, entityID: u32, $T: Type) -> bool
{
	#assert is_subclass_of(type_info(T), "IEntityComponent");

	table := _GetComponentTable(ecs, T);
	_, success := table_find(table, entityID);

	return success;
}

// In the 'private' functions of this module, we dont assert if T is a subclass of IEntityComponent
// since these functions should be only called from 'public' functions that already do so

_GetComponentTable :: (ecs: *EntityComponentSystem, $T: Type) -> *Table(u32, T)
{
	OFFSET :: #run _ComponentTableOffset(T);
	#assert OFFSET >= 0 "EntityComponentSystem has no hash table of this component type.\n";

	return cast(*Table(u32, T)) (cast(*u8) ecs + OFFSET);
}

_ComponentTableOffset :: ($T: Type) -> s64
{
	typeTableName := tprint("%Table", type_info(T).name);
	for type_info(EntityComponentSystem).members
	{
		if it.name == typeTableName
			return it.offset_in_bytes;
	}

	return -1;
}


#import, file "IEntityComponent.jai";

#import "Basic";
#import "Compiler";
#import "Hash_Table";
