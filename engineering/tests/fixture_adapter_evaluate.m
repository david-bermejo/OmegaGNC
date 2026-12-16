function [metrics,units] = fixture_adapter_evaluate(out,~)
    metrics = struct('amplitude',double(out.adapter_signal(end)));
    units = struct('amplitude',"1");
end
