package com.rally.analysis.command;

import org.springframework.http.HttpStatus;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestTemplate;
import org.springframework.web.server.ResponseStatusException;

import com.fasterxml.jackson.databind.JsonNode;

@Service
public class AnalysisHealthCommand implements AnalysisCommand<Void, JsonNode>{
	
	//AI 서버 주소
	private final String aiServerUrl = 
			"http://127.0.0.1:8000";
	
	//HTTP 통신 객체
	private final RestTemplate restTemplate;
	
	public AnalysisHealthCommand() {
		SimpleClientHttpRequestFactory factory=
				new SimpleClientHttpRequestFactory();
		factory.setConnectTimeout(3000);
		factory.setReadTimeout(5000);
		
		restTemplate = new RestTemplate(factory);
	}
	@Override
	public JsonNode execute(Void data) {
		// TODO Auto-generated method stub
		try {
			return restTemplate.getForObject(aiServerUrl + "/health", JsonNode.class);
			
		}catch(RestClientException e) {
			throw new ResponseStatusException(HttpStatus.BAD_GATEWAY,"AI 서버 연결 실패",e);
		}
		
	}

}
