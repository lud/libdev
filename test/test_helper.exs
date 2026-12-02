ExUnit.start(
  exclude:
    if Libdev.OrderedJSON.supports_formatting?() do
      []
    else
      [:requires_json_format]
    end
)
