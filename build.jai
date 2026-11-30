

build :: () 
{
	w := compiler_create_workspace();

	if !w 
	{
		print("Workspace creation failed.\n");
		return;
	}

	targetOptions := get_build_options(w);
	targetOptions.output_executable_name = "program";
	targetOptions.output_path = ".exe";
	
	set_build_options(targetOptions, w);

	compiler_begin_intercept(w);
	add_build_file(tprint("%/src/main.jai", #filepath), w);
	
	components: [..]Type_Info_Struct;
	generated := false;
	while true
	{
		message := compiler_wait_for_message();
		if !message
			break;

		if message.kind == 
		{
			case .TYPECHECKED;
				_GetComponents(cast(*Message_Typechecked) message, *components);
			
			case .PHASE;
				phase := cast(*Message_Phase) message;
				if phase.phase == .TYPECHECKED_ALL_WE_CAN && !generated
				{
					generated = true;
					builder: String_Builder;
					print_to_builder(*builder, "EntityComponentSystem :: struct {\n");
					
					for components
						print_to_builder(*builder, "%Table: Table(u32, %);\n", it.name, it.name);
					print_to_builder(*builder, "}\n");
					
					add_build_string(builder_to_string(*builder), w);
				}

			case .COMPLETE;
				break;
		}
	}

	compiler_end_intercept(w);
	set_build_options_dc(.{ do_output = false });
}

_GetComponents :: (message: *Message_Typechecked, components: *[..]Type_Info_Struct)
{
	prefix := tprint("%/src/", #filepath);
	for message.structs
	{
		file := it.expression.location.enclosing_load.fully_pathed_filename;

		if !begins_with(file, prefix)
			continue;

		if _IsChildOfComponentInterface(it.expression.defined_type)
		{
			array_add(components, it.expression.defined_type.*);
		}
	}
}

_IsChildOfComponentInterface :: (type: *Type_Info_Struct) -> bool
{
	for type.members
	{
		if it.type.type != .STRUCT
			continue;

		memberType := cast(*Type_Info_Struct) it.type;

		if equal(memberType.name, "IEntityComponent")
			return true;
	}

	return false;
}

#run build();

#import "Basic";
#import "Compiler";
#import "String";
